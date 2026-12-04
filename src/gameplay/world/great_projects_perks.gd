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

## Formula F4: linear-to-logarithmic per-stage & refinement lever `L_eff(per_stage, s, R) = per_stage * (s + ln(1 + R))`.
## Returns `0.0` whenever `s <= 0` or `per_stage <= 0.0`.
static func l_eff(per_stage: float, s: int, r: int = 0) -> float:
	if s <= 0 or per_stage <= 0.0:
		return 0.0
	return per_stage * (float(s) + log(1.0 + float(maxi(0, r))))

## Formula F4: effective scale argument `E = s_eff + ln(1 + R_eff)` for a monument record
## (`0.0` when `"unbuilt"` or `"unpaid"`, `stage - 1` when `"damaged"`, `stage + ln(1 + R)` when `"intact"`).
static func eff_scale_e(gd: GameData, rec: Dictionary) -> float:
	var s_eff: int = _Catalog.effective_stage(rec)
	if s_eff <= 0:
		return 0.0
	var r_eff: int = _Catalog.effective_refinement(gd, rec)
	return float(s_eff) + log(1.0 + float(r_eff))

## Formula F4: hyperbolic reduction multiplier `H_red(x, c) = 1 / (1 + c * x)` strictly in `(0, 1]`.
static func h_red(x: float, c: float) -> float:
	if x <= 0.0 or c <= 0.0:
		return 1.0
	return 1.0 / (1.0 + c * x)

## Formula F4: asymptotic bounded cap bonus `A_cap = M_asym * (c_a * (1 + R)) / (1 + c_a * (1 + R))` strictly in `[0, M_asym)`.
## Returns `0.0` whenever `is_complete` is false.
static func a_cap(is_complete: bool, r: int, m_asym: float, c_a: float = 0.5) -> float:
	if not is_complete or m_asym <= 0.0 or c_a <= 0.0:
		return 0.0
	var z: float = c_a * float(1 + maxi(0, r))
	return m_asym * (z / (1.0 + z))

## Formula F4: divide-the-miss probability/fit lift `D_miss(p, c_m, x) = 1 - (1 - p) / (1 + c_m * x)` strictly in `[0, 1]`.
static func d_miss(p: float, c_m: float, x: float) -> float:
	var p_clamped: float = clampf(p, 0.0, 1.0)
	if x <= 0.0 or c_m <= 0.0:
		return p_clamped
	return clampf(1.0 - (1.0 - p_clamped) / (1.0 + c_m * x), 0.0, 1.0)

## Lightweight O(K) revision signature across all standing Great Projects for cache invalidation
## (ensures tests mutating `db.put("great_projects", ...)` directly are reflected immediately).
static func state_signature(db: WorldDB) -> int:
	if db == null or db.count(_Catalog.TABLE) == 0:
		return 0
	var sig: int = db.count(_Catalog.TABLE) * 1000003
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var st_code: int = 1 if str(rec.get("standing_state", "")) == _Catalog.STANDING_INTACT else (2 if str(rec.get("standing_state", "")) == _Catalog.STANDING_DAMAGED else 0)
		var h: int = (int(rec.get("stage", 0)) * 31 + int(rec.get("refinement", 0)) * 7 + st_code) ^ str(rec.get("place_id", "")).hash()
		sig = (sig * 33 + h) & 0x7fffffff
	return sig

## Evaluates Formula F5 gates for a per-stage active lever (e.g. `dan_lo` seat craft divider at `1 <= s_eff < N_k`),
## allowing `effective_stage >= 1` while still blocking `"unbuilt"`, `"unpaid"`, hostile/war, and `O == 0` outsiders.
static func access_check_lever(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	if place.is_empty():
		return {"ok": false, "fee": 0, "reason": "missing_place", "access_tier": "none", "holder_id": "", "holder_kind": "unheld"}
	var pid: String = str(place.get("id", ""))
	var rec: Dictionary = _Catalog.place_record(db, pid)
	if rec.is_empty():
		return {"ok": false, "fee": 0, "reason": "no_project", "access_tier": "none", "holder_id": "", "holder_kind": "unheld"}
	if _Catalog.is_complete_active(gd, rec):
		return _Sim.access_check(gd, db, player, place)
	var ss: String = str(rec.get("standing_state", _Catalog.STANDING_UNBUILT))
	if ss == _Catalog.STANDING_UNPAID:
		return {"ok": false, "fee": 0, "reason": "monument_unpaid", "access_tier": "paused", "holder_id": "", "holder_kind": "unheld"}
	if _Catalog.effective_stage(rec) <= 0:
		return {"ok": false, "fee": 0, "reason": "monument_unbuilt", "access_tier": "locked", "holder_id": "", "holder_kind": "unheld"}
	var prov: Dictionary = _Catalog.resolve_province(db, place, null)
	var holder: String = _Catalog.gp_holder(db, place, prov, rec)
	var hkind: String = _Catalog.holder_kind(holder)
	if holder == "":
		return {"ok": true, "fee": 0, "reason": "", "access_tier": "unheld", "holder_id": "", "holder_kind": "unheld"}
	if hkind == "player":
		var is_owner: bool = player != null and holder == "player:" + player.id
		return {"ok": is_owner, "fee": 0, "reason": "" if is_owner else "not_owner", "access_tier": "own_ground" if is_owner else "refused", "holder_id": holder, "holder_kind": "player"}
	var sect: Dictionary = db.peek_record("sects", holder) if db != null else {}
	var o_dial: int = int(Dictionary(sect.get("dials", {})).get("openness", 2))
	var st: float = _Sim.player_standing_raw(db, holder, player)
	var c: Dictionary = _Catalog.constants(gd)
	if st <= float(c.get("hostile_threshold", -30)) or _Sim.is_player_at_war_with_raw(db, player, sect):
		return {"ok": false, "fee": 0, "reason": "hostile_or_war", "access_tier": "refused", "holder_id": holder, "holder_kind": "sect"}
	if player != null and player.sect_id != "":
		if player.sect_id == holder or (str(sect.get("lord_id", "")) != "" and player.sect_id == str(sect.get("lord_id", ""))):
			return {"ok": true, "fee": 0, "reason": "", "access_tier": "member", "holder_id": holder, "holder_kind": "sect"}
	if player != null and bool(Dictionary(rec.get("patron_ids", {})).get(player.id, false)):
		return {"ok": true, "fee": 0, "reason": "", "access_tier": "patron", "holder_id": holder, "holder_kind": "sect"}
	if o_dial <= 0:
		return {"ok": false, "fee": 0, "reason": "sect_closed", "access_tier": "refused", "holder_id": holder, "holder_kind": "sect"}
	if st >= float(c.get("honored_standing", 75)):
		return {"ok": true, "fee": 0, "reason": "", "access_tier": "honored", "holder_id": holder, "holder_kind": "sect"}
	var kd: Dictionary = _Catalog.kind_def(gd, str(rec.get("kind", "")))
	var fee_base: int = int(kd.get("fee_base", 0))
	if fee_base <= 0:
		return {"ok": true, "fee": 0, "reason": "", "access_tier": "passive", "holder_id": holder, "holder_kind": "sect"}
	var r_scales: Array = c.get("realm_fee_scale", [1, 5, 30, 150, 750])
	var r_scale: float = float(r_scales[clampi(player.realm_index if player != null else 0, 0, r_scales.size() - 1)])
	var o_mults: Array = c.get("openness_fee_mult", [0.0, 2.0, 1.5, 1.2, 1.0])
	var o_mult: float = float(o_mults[clampi(o_dial, 1, o_mults.size() - 1)])
	var st_mult: float = float(c.get("standing_discount_friendly", 0.5)) if st >= float(c.get("friendly_standing", 40)) else (1.0 - float(c.get("standing_slope", 0.002)) * st)
	var fee: int = maxi(1, _Catalog.round_half_up(float(fee_base) * r_scale * o_mult * st_mult))
	return {"ok": true, "fee": fee, "reason": "", "access_tier": "outsider", "holder_id": holder, "holder_kind": "sect"}

## Checks whether an active Signature Landmark Perk at [param place_or_id] is usable for [param player].
## Free tiers (`unheld`, `own_ground`, `member`, `patron`, `honored`) apply automatically; paid continuous-cadence
## outsiders (`thuong_hoi_quan`, `tang_kinh_cac`, `linh_dien`, `tu_linh_dai_tran`) require an active pass in
## `player.gp_access_toggles` unless [param require_toggle_for_paid] is false.
static func is_active_perk_enabled(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_or_id: Variant,
	expected_kind: String = "",
	require_toggle_for_paid: bool = true
) -> Dictionary:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {"ok": false, "active": false, "fee": 0, "holder_id": "", "access_tier": "none", "reason": "no_project", "refinement": 0, "stage": 0, "kind": "", "place_id": ""}
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	if place.is_empty():
		return {"ok": false, "active": false, "fee": 0, "holder_id": "", "access_tier": "none", "reason": "missing_place", "refinement": 0, "stage": 0, "kind": "", "place_id": ""}
	var pid: String = str(place.get("id", ""))
	var rec: Dictionary = _Catalog.place_record(db, pid)
	if rec.is_empty():
		return {"ok": false, "active": false, "fee": 0, "holder_id": "", "access_tier": "none", "reason": "no_project", "refinement": 0, "stage": 0, "kind": "", "place_id": pid}
	var kind: String = str(rec.get("kind", ""))
	if expected_kind != "" and kind != expected_kind:
		return {"ok": false, "active": false, "fee": 0, "holder_id": "", "access_tier": "none", "reason": "wrong_kind", "refinement": 0, "stage": 0, "kind": kind, "place_id": pid}
	if not _Catalog.is_perk_active(gd, rec):
		return {"ok": false, "active": false, "fee": 0, "holder_id": "", "access_tier": "locked", "reason": "monument_incomplete", "refinement": 0, "stage": _Catalog.effective_stage(rec), "kind": kind, "place_id": pid}
	var chk: Dictionary = _Sim.access_check(gd, db, player, place)
	if not bool(chk.get("ok", false)):
		return {
			"ok": false,
			"active": false,
			"fee": 0,
			"holder_id": str(chk.get("holder_id", "")),
			"access_tier": str(chk.get("access_tier", "refused")),
			"reason": str(chk.get("reason", "refused")),
			"refinement": _Catalog.effective_refinement(gd, rec),
			"stage": _Catalog.effective_stage(rec),
			"kind": kind,
			"place_id": pid,
		}
	var fee: int = int(chk.get("fee", 0))
	var cadence: String = str(chk.get("cadence", ""))
	if require_toggle_for_paid and fee > 0 and (cadence == "seasonal" or cadence == "yearly_array"):
		var toggled: bool = player != null and player.gp_access_toggles.has(pid)
		if not toggled:
			return {
				"ok": true,
				"active": false,
				"fee": fee,
				"holder_id": str(chk.get("holder_id", "")),
				"access_tier": str(chk.get("access_tier", "outsider")),
				"reason": "pass_not_enabled",
				"refinement": _Catalog.effective_refinement(gd, rec),
				"stage": _Catalog.effective_stage(rec),
				"kind": kind,
				"place_id": pid,
			}
	return {
		"ok": true,
		"active": true,
		"fee": fee,
		"holder_id": str(chk.get("holder_id", "")),
		"access_tier": str(chk.get("access_tier", "")),
		"reason": "",
		"refinement": _Catalog.effective_refinement(gd, rec),
		"stage": _Catalog.effective_stage(rec),
		"kind": kind,
		"place_id": pid,
	}

## Charges a per-use outsider access fee (`dan_lo`, `tinh_that`) via `MoneyLedger.player_pay(..., "sect:" + holder_id, fee, "great_project_fee")`.
## Returns `{ok, paid, fee, holder_id, access_tier, reason}`.
static func charge_per_use_perk_fee(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_or_id: Variant,
	expected_kind: String = "",
	allow_partial_stage: bool = false
) -> Dictionary:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {"ok": true, "paid": 0, "fee": 0, "holder_id": "", "access_tier": "none", "reason": ""}
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	if place.is_empty():
		return {"ok": true, "paid": 0, "fee": 0, "holder_id": "", "access_tier": "none", "reason": ""}
	var pid: String = str(place.get("id", ""))
	var rec: Dictionary = _Catalog.place_record(db, pid)
	if rec.is_empty() or (expected_kind != "" and str(rec.get("kind", "")) != expected_kind):
		return {"ok": true, "paid": 0, "fee": 0, "holder_id": "", "access_tier": "none", "reason": ""}
	var chk: Dictionary = access_check_lever(gd, db, player, place) if allow_partial_stage else _Sim.access_check(gd, db, player, place)
	if not bool(chk.get("ok", false)):
		return {"ok": false, "paid": 0, "fee": 0, "holder_id": str(chk.get("holder_id", "")), "access_tier": str(chk.get("access_tier", "refused")), "reason": str(chk.get("reason", "refused"))}
	var fee: int = int(chk.get("fee", 0))
	var holder_id: String = str(chk.get("holder_id", ""))
	if fee <= 0 or holder_id == "" or _Catalog.holder_kind(holder_id) != "sect":
		return {"ok": true, "paid": 0, "fee": 0, "holder_id": holder_id, "access_tier": str(chk.get("access_tier", "")), "reason": ""}
	if player == null or player.linh_thach < fee:
		return {"ok": false, "paid": 0, "fee": fee, "holder_id": holder_id, "access_tier": str(chk.get("access_tier", "outsider")), "reason": "insufficient_stones"}
	var paid: int = MoneyLedger.player_pay(db, player, "sect:" + holder_id, fee, "great_project_fee")
	return {"ok": paid >= fee, "paid": paid, "fee": fee, "holder_id": holder_id, "access_tier": str(chk.get("access_tier", "outsider")), "reason": "" if paid >= fee else "insufficient_stones"}

## Resolves the dominant vein element (`moc`/`hoa`/`tho`/`kim`/`thuy`) for a `linh_mach_cu` at [param place].
static func vein_element_for_place(gd: GameData, db: WorldDB, place: Dictionary, rec: Dictionary = {}) -> String:
	var explicit_e: String = str(rec.get("vein_element", ""))
	if _BASE_ELEMENTS.has(explicit_e):
		return explicit_e
	var pe: String = str(place.get("element", ""))
	if _BASE_ELEMENTS.has(pe):
		return pe
	# Check same-province spirit_vein / hot_spring places first.
	var vid: String = str(place.get("province_id", ""))
	if db != null and vid != "":
		var prov: Dictionary = db.peek_record(Provinces.TABLE, vid)
		if not prov.is_empty():
			for raw_pid in Array(prov.get("places", [])):
				var vp: Dictionary = db.peek_record("places", str(raw_pid))
				var vk: String = str(vp.get("kind", ""))
				if vk == "spirit_vein" or vk == "hot_spring":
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
	var src: Dictionary = {}
	if qi.get("natural", null) is Dictionary and not (qi["natural"] as Dictionary).is_empty():
		src = qi["natural"] as Dictionary
	elif qi.get("shares", null) is Dictionary:
		src = qi["shares"] as Dictionary
	var best_e: String = ""
	var best_v: float = -1.0
	for e in _BASE_ELEMENTS:
		var v: float = float(src.get(e, 0.0))
		if v > best_v:
			best_v = v
			best_e = e
	return best_e if best_v > 0.0 else ""

# --- 1 & 2. Land Qi, Settled Cap, Element Push & Layer-1 Array Upkeep ---------------------

## Returns place-scoped Layer-2 density bonus from `tu_linh_dai_tran` (`ΔD2u`) or `linh_mach_cu` (`ΔD2p`).
## Returns `{total, d2u, d2p, kind, label, breakdown}`.
static func place_density_bonus(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {"total": 0.0, "d2u": 0.0, "d2p": 0.0, "kind": "", "label": "", "breakdown": null}
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	if place.is_empty():
		return {"total": 0.0, "d2u": 0.0, "d2p": 0.0, "kind": "", "label": "", "breakdown": null}
	var rec: Dictionary = _Catalog.place_record(db, str(place.get("id", "")))
	if rec.is_empty():
		return {"total": 0.0, "d2u": 0.0, "d2p": 0.0, "kind": "", "label": "", "breakdown": null}
	var s_eff: int = _Catalog.effective_stage(rec)
	if s_eff <= 0:
		return {"total": 0.0, "d2u": 0.0, "d2p": 0.0, "kind": str(rec.get("kind", "")), "label": "", "breakdown": null}
	var r_eff: int = _Catalog.effective_refinement(gd, rec)
	var kind: String = str(rec.get("kind", ""))
	var kd: Dictionary = _Catalog.kind_def(gd, kind)
	var ps: Dictionary = Dictionary(kd.get("per_stage", {}))
	var d2u: float = 0.0
	var d2p: float = 0.0
	if kind == "tu_linh_dai_tran":
		d2u = l_eff(float(ps.get("density_d2u", 0.12)), s_eff, r_eff)
	elif kind == "linh_mach_cu":
		d2p = l_eff(float(ps.get("density_d2p", 0.05)), s_eff, r_eff)
	else:
		return {"total": 0.0, "d2u": 0.0, "d2p": 0.0, "kind": kind, "label": "", "breakdown": null}
	var total: float = d2u + d2p
	var lbl: String = "%s (%s)" % [str(kd.get("name_en", kind)), str(kd.get("name_vi", kind))]
	var bd := Breakdown.new("Great Project Density")
	bd.add(lbl, total)
	return {"total": total, "d2u": d2u, "d2p": d2p, "kind": kind, "label": lbl, "breakdown": bd}

## Returns `tu_linh_dai_tran` city `settled_density_cap` lift (`< +0.30`, `1.80 -> < 2.10`).
## Returns `{lift, active, kind, label, breakdown}`.
static func settled_cap_lift(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {"lift": 0.0, "active": false, "kind": "", "label": "", "breakdown": null}
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	if place.is_empty():
		return {"lift": 0.0, "active": false, "kind": "", "label": "", "breakdown": null}
	var rec: Dictionary = _Catalog.place_record(db, str(place.get("id", "")))
	if rec.is_empty() or str(rec.get("kind", "")) != "tu_linh_dai_tran" or not _Catalog.is_perk_active(gd, rec):
		return {"lift": 0.0, "active": false, "kind": str(rec.get("kind", "")), "label": "", "breakdown": null}
	var r_eff: int = _Catalog.effective_refinement(gd, rec)
	var kd: Dictionary = _Catalog.kind_def(gd, "tu_linh_dai_tran")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var lift: float = a_cap(true, r_eff, float(pk.get("settled_density_cap_m", 0.30)), float(pk.get("settled_density_cap_c", 0.5)))
	var lbl: String = str(kd.get("perk_name_en", "Qi Spiral Convergence"))
	var bd := Breakdown.new("Settled Density Cap Lift")
	bd.add(lbl, lift)
	return {"lift": lift, "active": true, "kind": "tu_linh_dai_tran", "label": lbl, "breakdown": bd}

## Returns `linh_mach_cu` vein element share push `Δs_2 = +5 * (s + ln(1+R))` at [param place_or_id].
## Returns `{element, push, kind, label}`.
static func place_element_push(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {"element": "", "push": 0.0, "kind": "", "label": ""}
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	if place.is_empty():
		return {"element": "", "push": 0.0, "kind": "", "label": ""}
	var rec: Dictionary = _Catalog.place_record(db, str(place.get("id", "")))
	if rec.is_empty() or str(rec.get("kind", "")) != "linh_mach_cu":
		return {"element": "", "push": 0.0, "kind": "", "label": ""}
	var s_eff: int = _Catalog.effective_stage(rec)
	if s_eff <= 0:
		return {"element": "", "push": 0.0, "kind": "linh_mach_cu", "label": ""}
	var elem: String = vein_element_for_place(gd, db, place, rec)
	if elem == "":
		return {"element": "", "push": 0.0, "kind": "linh_mach_cu", "label": ""}
	var r_eff: int = _Catalog.effective_refinement(gd, rec)
	var kd: Dictionary = _Catalog.kind_def(gd, "linh_mach_cu")
	var ps: Dictionary = Dictionary(kd.get("per_stage", {}))
	var push: float = l_eff(float(ps.get("vein_element_push", 5.0)), s_eff, r_eff)
	return {"element": elem, "push": push, "kind": "linh_mach_cu", "label": str(kd.get("name_en", "Vein Canal"))}

## Returns `tu_linh_dai_tran` Layer-1 yearly `Tụ Linh Trận` upkeep multiplier (`H_red(1+R, 0.20)`, min `1` LT, F5-gated).
## Returns `{mult, active, min_upkeep, fee, access_tier, label, breakdown}`.
static func layer1_array_upkeep_mult(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {"mult": 1.0, "active": false, "min_upkeep": 1, "fee": 0, "access_tier": "none", "label": "", "breakdown": null}
	var st: Dictionary = is_active_perk_enabled(gd, db, player, place_or_id, "tu_linh_dai_tran", true)
	if not bool(st.active):
		return {"mult": 1.0, "active": false, "min_upkeep": 1, "fee": int(st.fee), "access_tier": str(st.access_tier), "label": "", "breakdown": null}
	var r_eff: int = int(st.refinement)
	var kd: Dictionary = _Catalog.kind_def(gd, "tu_linh_dai_tran")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var mult: float = h_red(float(1 + r_eff), float(pk.get("layer1_array_upkeep_c", 0.20)))
	var min_up: int = maxi(1, int(pk.get("layer1_array_upkeep_min", 1)))
	var lbl: String = str(kd.get("perk_name_en", "Qi Spiral Convergence"))
	var bd := Breakdown.new("Tụ Linh Trận Yearly Upkeep")
	bd.base("Base upkeep multiplier", 1.0)
	bd.mul(lbl, mult)
	return {"mult": mult, "active": true, "min_upkeep": min_up, "fee": int(st.fee), "access_tier": str(st.access_tier), "label": lbl, "breakdown": bd}

# --- 2 & 3. Herb Fit, Reserve Drain, Province Herb/Cap/Infra/Shock, Private Field Age -----

## Applies `linh_mach_cu` Living Vein Irrigation divide-the-miss `D_miss(fit, 0.25, 1 + R)` at [param place_or_id].
## If [param herb_element] is non-empty, applies when it matches the vein's element (or when vein element is unset).
## Returns `{fit, base_fit, active, vein_element, label, breakdown}`.
static func herb_fit_apply(gd: GameData, db: WorldDB, place_or_id: Variant, base_fit: float, herb_element: String = "") -> Dictionary:
	var bf: float = clampf(base_fit, 0.0, 1.0)
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {"fit": bf, "base_fit": bf, "active": false, "vein_element": "", "label": "", "breakdown": null}
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	if place.is_empty():
		return {"fit": bf, "base_fit": bf, "active": false, "vein_element": "", "label": "", "breakdown": null}
	var rec: Dictionary = _Catalog.place_record(db, str(place.get("id", "")))
	if rec.is_empty() or str(rec.get("kind", "")) != "linh_mach_cu" or not _Catalog.is_perk_active(gd, rec):
		return {"fit": bf, "base_fit": bf, "active": false, "vein_element": "", "label": "", "breakdown": null}
	var ve: String = vein_element_for_place(gd, db, place, rec)
	if herb_element != "" and ve != "" and herb_element != ve:
		return {"fit": bf, "base_fit": bf, "active": false, "vein_element": ve, "label": "", "breakdown": null}
	var r_eff: int = _Catalog.effective_refinement(gd, rec)
	var kd: Dictionary = _Catalog.kind_def(gd, "linh_mach_cu")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var fit_p: float = d_miss(bf, float(pk.get("herb_fit_cm", 0.25)), float(1 + r_eff))
	var lbl: String = str(kd.get("perk_name_en", "Living Vein Irrigation"))
	var bd := Breakdown.new("Herb Fit")
	bd.base("Base herb fit", bf)
	bd.add(lbl, fit_p - bf)
	return {"fit": fit_p, "base_fit": bf, "active": true, "vein_element": ve, "label": lbl, "breakdown": bd}

## Returns `linh_mach_cu` excess reserve drain multiplier (`min` in province) for [param site_kind].
## STRICTLY returns `1.0` for `linh_thach` (`exclude_site_kinds`, `AC-GP-11`).
static func reserve_drain_mult(gd: GameData, db: WorldDB, province_or_id: Variant, site_kind: String) -> float:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return 1.0
	var kd: Dictionary = _Catalog.kind_def(gd, "linh_mach_cu")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var excl: Array = Array(pk.get("exclude_site_kinds", ["linh_thach"]))
	if _Catalog.str_array_has(excl, site_kind) or site_kind == "linh_thach":
		return 1.0
	var vid: String = str((province_or_id as Dictionary).get("id", "")) if province_or_id is Dictionary else str(province_or_id)
	if vid == "":
		return 1.0
	var c_drain: float = float(pk.get("reserve_drain_c", 0.25))
	var best: float = 1.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("province_id", "")) != vid or str(rec.get("kind", "")) != "linh_mach_cu":
			continue
		if not _Catalog.is_perk_active(gd, rec):
			continue
		var m: float = h_red(float(1 + _Catalog.effective_refinement(gd, rec)), c_drain)
		if m < best:
			best = m
	return best

## Batch O(K) map `province_id -> non-linh_thach reserve drain multiplier` for `MapProduction.season`.
static func reserve_drain_by_province(gd: GameData, db: WorldDB) -> Dictionary:
	var out := {}
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return out
	var pk: Dictionary = Dictionary(_Catalog.kind_def(gd, "linh_mach_cu").get("perk", {}))
	var c_drain: float = float(pk.get("reserve_drain_c", 0.25))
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

## Sums additive `linh_dien` province herb output `out[gp, herb]` and mortal population capacity `cap_b`
## across all active `linh_dien` monuments in [param province_or_id] (`AC-GP-28`).
## Returns `{herb_out, cap_b, breakdown}`.
static func province_herb_out_and_cap(gd: GameData, db: WorldDB, province_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {"herb_out": 0.0, "cap_b": 0.0, "breakdown": null}
	var vid: String = str((province_or_id as Dictionary).get("id", "")) if province_or_id is Dictionary else str(province_or_id)
	if vid == "":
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

## Sums additive `infra[gp]` across `thien_the` (`+300`), `thuong_hoi_quan` (`+350`), and `hai_de` (`+400`)
## in [param province_or_id] (`AC-GP-28`).
static func province_infra_bonus(gd: GameData, db: WorldDB, province_or_id: Variant) -> float:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return 0.0
	var vid: String = str((province_or_id as Dictionary).get("id", "")) if province_or_id is Dictionary else str(province_or_id)
	if vid == "":
		return 0.0
	var total: float = 0.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("province_id", "")) != vid:
			continue
		var s_eff: int = _Catalog.effective_stage(rec)
		if s_eff <= 0:
			continue
		var kind: String = str(rec.get("kind", ""))
		var per_inf: float = float(Dictionary(_Catalog.kind_def(gd, kind).get("per_stage", {})).get("infra", 0.0))
		if per_inf > 0.0:
			total += l_eff(per_inf, s_eff, _Catalog.effective_refinement(gd, rec))
	return total

## Batch O(K) province bonus maps `{infra: {vid: float}, cap_b: {vid: float}, herb_out: {vid: float}}`
## for `Provinces._sync_bstats_packed` and `Provinces._season`.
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
		if s_eff <= 0:
			continue
		var vid: String = str(rec.get("province_id", ""))
		if vid == "":
			continue
		var kind: String = str(rec.get("kind", ""))
		var ps: Dictionary = Dictionary(_Catalog.kind_def(gd, kind).get("per_stage", {}))
		var r_eff: int = _Catalog.effective_refinement(gd, rec)
		var per_inf: float = float(ps.get("infra", 0.0))
		if per_inf > 0.0:
			infra_map[vid] = float(infra_map.get(vid, 0.0)) + l_eff(per_inf, s_eff, r_eff)
		var per_cap: float = float(ps.get("cap_b", 0.0))
		if per_cap > 0.0:
			capb_map[vid] = float(capb_map.get(vid, 0.0)) + l_eff(per_cap, s_eff, r_eff)
		var per_herb: float = float(ps.get("herb_out", 0.0))
		if per_herb > 0.0:
			herb_map[vid] = float(herb_map.get(vid, 0.0)) + l_eff(per_herb, s_eff, r_eff)
	return {"infra": infra_map, "cap_b": capb_map, "herb_out": herb_map}

## Returns multiplicative shock mitigation (`min` multiplier in province) for `Provinces._apply_event_hits`:
## - `"raid"` / `"beast_tide"`: `ho_thanh_dai_tran` `H_red(E, 0.25)`
## - `"blight"`: completed `linh_dien` `H_red(1 + R, 0.40)`
static func province_shock_mult(gd: GameData, db: WorldDB, province_or_id: Variant, event_kind: String) -> float:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return 1.0
	var vid: String = str((province_or_id as Dictionary).get("id", "")) if province_or_id is Dictionary else str(province_or_id)
	if vid == "":
		return 1.0
	var best: float = 1.0
	if event_kind == "raid" or event_kind == "beast_tide":
		var c_sh: float = float(Dictionary(_Catalog.kind_def(gd, "ho_thanh_dai_tran").get("per_stage", {})).get("shock_c", 0.25))
		for rec_v in db.all(_Catalog.TABLE):
			if not (rec_v is Dictionary):
				continue
			var rec: Dictionary = rec_v as Dictionary
			if str(rec.get("province_id", "")) != vid or str(rec.get("kind", "")) != "ho_thanh_dai_tran":
				continue
			var e_val: float = eff_scale_e(gd, rec)
			if e_val > 0.0:
				var m: float = h_red(e_val, c_sh)
				if m < best:
					best = m
	elif event_kind == "blight":
		var c_bl: float = float(Dictionary(_Catalog.kind_def(gd, "linh_dien").get("perk", {})).get("blight_c", 0.40))
		for rec_v in db.all(_Catalog.TABLE):
			if not (rec_v is Dictionary):
				continue
			var rec: Dictionary = rec_v as Dictionary
			if str(rec.get("province_id", "")) != vid or str(rec.get("kind", "")) != "linh_dien":
				continue
			if not _Catalog.is_perk_active(gd, rec):
				continue
			var m: float = h_red(float(1 + _Catalog.effective_refinement(gd, rec)), c_bl)
			if m < best:
				best = m
	return best

## Returns `linh_dien` Century Terrace direct `Δage` multiplier `1 + A_cap(M=0.10, c_a=0.5) < 1.10` (F5-gated;
## NEVER routed through logarithmic `hgp`). Returns `{mult, bonus, active, fee, access_tier, label, breakdown}`.
static func private_field_age_mult(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {"mult": 1.0, "bonus": 0.0, "active": false, "fee": 0, "access_tier": "none", "label": "", "breakdown": null}
	var st: Dictionary = is_active_perk_enabled(gd, db, player, place_or_id, "linh_dien", true)
	if not bool(st.active):
		return {"mult": 1.0, "bonus": 0.0, "active": false, "fee": int(st.fee), "access_tier": str(st.access_tier), "label": "", "breakdown": null}
	var kd: Dictionary = _Catalog.kind_def(gd, "linh_dien")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var bonus: float = a_cap(true, int(st.refinement), float(pk.get("field_age_m", 0.10)), float(pk.get("field_age_c", 0.5)))
	var mult: float = 1.0 + bonus
	var lbl: String = str(kd.get("perk_name_en", "Century Terrace Microclimate"))
	var bd := Breakdown.new("Private Spirit Field Aging")
	bd.base("Base aging multiplier", 1.0)
	bd.mul(lbl, mult)
	return {"mult": mult, "bonus": bonus, "active": true, "fee": int(st.fee), "access_tier": str(st.access_tier), "label": lbl, "breakdown": bd}

# --- 4 & 6. Travel Terrain, Hazard, Arrival Eta & Harbour Port Routes ---------------------

## True if [param biome_name] is a mountain / karst / highland / gorge biome eligible for `thien_the` terrain cut.
static func is_mountain_biome(biome_name: String) -> bool:
	var n: String = biome_name.strip_edges().to_lower()
	return _MOUNTAIN_BIOMES.has(n) or _MOUNTAIN_BIOMES.has(n.replace("_", " "))

## Returns `thien_the` terrain cost multiplier `H_red(E, 0.15)` (`min` in province) for mountain/karst/highland/gorge tiles.
static func travel_terrain_mult(gd: GameData, db: WorldDB, province_or_id: Variant, biome_name: String) -> float:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0 or not is_mountain_biome(biome_name):
		return 1.0
	var vid: String = str((province_or_id as Dictionary).get("id", "")) if province_or_id is Dictionary else str(province_or_id)
	if vid == "":
		return 1.0
	var c_tc: float = float(Dictionary(_Catalog.kind_def(gd, "thien_the").get("per_stage", {})).get("terrain_cost_c", 0.15))
	var best: float = 1.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("province_id", "")) != vid or str(rec.get("kind", "")) != "thien_the":
			continue
		var e_val: float = eff_scale_e(gd, rec)
		if e_val > 0.0:
			var m: float = h_red(e_val, c_tc)
			if m < best:
				best = m
	return best

## Returns `thien_the` province encounter hazard multiplier `H_red(1 + R, 0.30)` (`min` in province).
static func travel_hazard_mult(gd: GameData, db: WorldDB, province_or_id: Variant) -> float:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return 1.0
	var vid: String = str((province_or_id as Dictionary).get("id", "")) if province_or_id is Dictionary else str(province_or_id)
	if vid == "":
		return 1.0
	var c_hz: float = float(Dictionary(_Catalog.kind_def(gd, "thien_the").get("perk", {})).get("hazard_c", 0.30))
	var best: float = 1.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("province_id", "")) != vid or str(rec.get("kind", "")) != "thien_the":
			continue
		if not _Catalog.is_perk_active(gd, rec):
			continue
		var m: float = h_red(float(1 + _Catalog.effective_refinement(gd, rec)), c_hz)
		if m < best:
			best = m
	return best

## Returns `thien_the` arrival leftover-season cultivation multiplier `1 + A_cap(M=0.20, c_a=0.5) < 1.20` at destination.
## Returns `{mult, bonus, active, label, breakdown}`.
static func travel_arrival_eta_mult(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {"mult": 1.0, "bonus": 0.0, "active": false, "label": "", "breakdown": null}
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	if place.is_empty():
		return {"mult": 1.0, "bonus": 0.0, "active": false, "label": "", "breakdown": null}
	var rec: Dictionary = _Catalog.place_record(db, str(place.get("id", "")))
	if rec.is_empty() or str(rec.get("kind", "")) != "thien_the" or not _Catalog.is_perk_active(gd, rec):
		return {"mult": 1.0, "bonus": 0.0, "active": false, "label": "", "breakdown": null}
	var kd: Dictionary = _Catalog.kind_def(gd, "thien_the")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var bonus: float = a_cap(true, _Catalog.effective_refinement(gd, rec), float(pk.get("arrival_eta_m", 0.20)), float(pk.get("arrival_eta_c", 0.5)))
	var mult: float = 1.0 + bonus
	var lbl: String = str(kd.get("perk_name_en", "Lantern Sky-Bridge Waystation"))
	var bd := Breakdown.new("Arrival Cultivation Efficiency")
	bd.base("Base efficiency", 1.0)
	bd.mul(lbl, mult)
	return {"mult": mult, "bonus": bonus, "active": true, "label": lbl, "breakdown": bd}

## Returns `hai_de` coastal/river port route time multiplier `H_red(E, 0.12)` and storm/encounter hazard multiplier
## `H_red(1 + R, 0.35)` (`min` in province / at port place). Returns `{time_mult, hazard_mult, active}`.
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
		var match_v: bool = (vid != "" and str(rec.get("province_id", "")) == vid) or (pid != "" and str(rec.get("place_id", "")) == pid)
		if not match_v:
			continue
		var e_val: float = eff_scale_e(gd, rec)
		if e_val > 0.0:
			var mt: float = h_red(e_val, c_sp)
			if mt < best_t:
				best_t = mt
		if _Catalog.is_perk_active(gd, rec):
			var mh: float = h_red(float(1 + _Catalog.effective_refinement(gd, rec)), c_hz)
			if mh < best_h:
				best_h = mh
	return {"time_mult": best_t, "hazard_mult": best_h, "active": best_t < 1.0 or best_h < 1.0}

## Batch O(K) travel modifier lookup keyed by `province_id` and `region_id` for `Travel.plan`.
static func travel_modifier_maps(gd: GameData, db: WorldDB) -> Dictionary:
	var by_prov := {}
	var by_reg := {}
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {"by_prov": by_prov, "by_reg": by_reg}
	var tt_kd: Dictionary = _Catalog.kind_def(gd, "thien_the")
	var c_tc: float = float(Dictionary(tt_kd.get("per_stage", {})).get("terrain_cost_c", 0.15))
	var c_thz: float = float(Dictionary(tt_kd.get("perk", {})).get("hazard_c", 0.30))
	var hd_kd: Dictionary = _Catalog.kind_def(gd, "hai_de")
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
		var pid: String = str(rec.get("place_id", ""))
		var place: Dictionary = db.peek_record("places", pid)
		var rid: String = str(place.get("region_id", ""))
		if vid == "" and not place.is_empty():
			vid = str(place.get("province_id", ""))
		var complete: bool = _Catalog.is_perk_active(gd, rec)
		var r_eff: int = _Catalog.effective_refinement(gd, rec)
		var entry: Dictionary = by_prov.get(vid, {"terrain_mult": 1.0, "hazard_mult": 1.0, "port_time_mult": 1.0, "port_hazard_mult": 1.0})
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
			var r_ent: Dictionary = by_reg.get(rid, {"terrain_mult": 1.0, "hazard_mult": 1.0, "port_time_mult": 1.0, "port_hazard_mult": 1.0})
			r_ent["terrain_mult"] = minf(float(r_ent["terrain_mult"]), float(entry["terrain_mult"]))
			r_ent["hazard_mult"] = minf(float(r_ent["hazard_mult"]), float(entry["hazard_mult"]))
			r_ent["port_time_mult"] = minf(float(r_ent["port_time_mult"]), float(entry["port_time_mult"]))
			r_ent["port_hazard_mult"] = minf(float(r_ent["port_hazard_mult"]), float(entry["port_hazard_mult"]))
			by_reg[rid] = r_ent
	return {"by_prov": by_prov, "by_reg": by_reg}

# --- 5, 6, 7. Economy, Market VIP Broker, Water-Link Tau, Trade/Military Safe Equiv -------

## Returns `hai_de` Formula F water/port market-link transport threshold `τ` multiplier (`min` across endpoints, `AC-GP-28`).
static func water_link_tau_mult(gd: GameData, db: WorldDB, market_a_id: String, market_b_id: String) -> float:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return 1.0
	var c_tau: float = float(Dictionary(_Catalog.kind_def(gd, "hai_de").get("perk", {})).get("water_tau_c", 0.25))
	var regs := {}
	for mid in [market_a_id, market_b_id]:
		if mid == "":
			continue
		var m_rec: Dictionary = db.peek_record(WorldEconomy.TABLE, mid)
		var m_regs: Variant = m_rec.get("regions", null)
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
		var place: Dictionary = db.peek_record("places", str(rec.get("place_id", "")))
		var rid: String = str(place.get("region_id", ""))
		if rid == "":
			var pv: Dictionary = db.peek_record(Provinces.TABLE, str(rec.get("province_id", "")))
			rid = str(pv.get("region_id", ""))
		if not regs.has(rid):
			continue
		var m: float = h_red(float(1 + _Catalog.effective_refinement(gd, rec)), c_tau)
		if m < best:
			best = m
	return best

## Returns `thuong_hoi_quan` Trade-level equivalent (`max` in [param region_id], or across a market's regions).
static func region_trade_equiv(gd: GameData, db: WorldDB, region_id: String) -> float:
	if gd == null or db == null or region_id == "" or db.count(_Catalog.TABLE) == 0:
		return 0.0
	var per_tr: float = float(Dictionary(_Catalog.kind_def(gd, "thuong_hoi_quan").get("per_stage", {})).get("trade_equiv", 0.5))
	var best: float = 0.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("kind", "")) != "thuong_hoi_quan":
			continue
		var s_eff: int = _Catalog.effective_stage(rec)
		if s_eff <= 0:
			continue
		if _Catalog.record_region_id(db, rec) != region_id:
			continue
		var v: float = l_eff(per_tr, s_eff, _Catalog.effective_refinement(gd, rec))
		if v > best:
			best = v
	return best

## Returns `thuong_hoi_quan` Trade-level equivalent (`max` across all regions served by [param market_rec]).
static func market_trade_equiv(gd: GameData, db: WorldDB, market_rec: Dictionary) -> float:
	if gd == null or db == null or market_rec.is_empty() or db.count(_Catalog.TABLE) == 0:
		return 0.0
	var regs_v: Variant = market_rec.get("regions", null)
	if not (regs_v is Dictionary):
		return 0.0
	var best: float = 0.0
	for rid in (regs_v as Dictionary).keys():
		var v: float = region_trade_equiv(gd, db, str(rid))
		if v > best:
			best = v
	return best

## Sums additive `ho_thanh_dai_tran` Military-level equivalent into province `safe_v` (`AC-GP-28`).
static func province_military_safe_equiv(gd: GameData, db: WorldDB, province_or_id: Variant) -> float:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return 0.0
	var vid: String = str((province_or_id as Dictionary).get("id", "")) if province_or_id is Dictionary else str(province_or_id)
	if vid == "":
		return 0.0
	var per_mil: float = float(Dictionary(_Catalog.kind_def(gd, "ho_thanh_dai_tran").get("per_stage", {})).get("military_equiv", 0.5))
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

## Returns `ho_thanh_dai_tran` Military-level equivalent for [param region_id] (`max` of province additive sums).
static func region_military_safe_equiv(gd: GameData, db: WorldDB, region_id: String) -> float:
	if gd == null or db == null or region_id == "" or db.count(_Catalog.TABLE) == 0:
		return 0.0
	var per_mil: float = float(Dictionary(_Catalog.kind_def(gd, "ho_thanh_dai_tran").get("per_stage", {})).get("military_equiv", 0.5))
	var by_prov := {}
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("kind", "")) != "ho_thanh_dai_tran":
			continue
		var s_eff: int = _Catalog.effective_stage(rec)
		if s_eff <= 0 or _Catalog.record_region_id(db, rec) != region_id:
			continue
		var vid: String = str(rec.get("province_id", ""))
		by_prov[vid] = float(by_prov.get(vid, 0.0)) + l_eff(per_mil, s_eff, _Catalog.effective_refinement(gd, rec))
	var best: float = 0.0
	for v_val in by_prov.values():
		if float(v_val) > best:
			best = float(v_val)
	return best

## Returns `thuong_hoi_quan` Guild Broker Exchange (VIP Broker) terms at [param place_or_id] for [param player] (F5-gated).
## `bm_eff = 1.30 + 0.20 / (1 + 0.25(1+R))` MUST route strictly BEFORE `universal_buy_floor` (`0.84`, `AC-GP-10`).
## Returns `{active, dp_mult, bm_eff, universal_buy_floor, fee, access_tier, label, breakdown}`.
static func market_vip_terms(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {"active": false, "dp_mult": 1.0, "bm_eff": -1.0, "universal_buy_floor": 0.84, "fee": 0, "access_tier": "none", "label": "", "breakdown": null}
	var st: Dictionary = is_active_perk_enabled(gd, db, player, place_or_id, "thuong_hoi_quan", true)
	if not bool(st.active):
		return {"active": false, "dp_mult": 1.0, "bm_eff": -1.0, "universal_buy_floor": 0.84, "fee": int(st.fee), "access_tier": str(st.access_tier), "label": "", "breakdown": null}
	var r_eff: int = int(st.refinement)
	var kd: Dictionary = _Catalog.kind_def(gd, "thuong_hoi_quan")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var dp_mult: float = 1.0 + float(pk.get("slip_dp_c", 0.35)) * float(1 + r_eff)
	var bm_floor: float = float(pk.get("bm_floor", 1.30))
	var bm_base: float = float(pk.get("bm_base", 1.50))
	var bm_c: float = float(pk.get("bm_c", 0.25))
	var bm_eff: float = bm_floor + (bm_base - bm_floor) * h_red(float(1 + r_eff), bm_c)
	var ufloor: float = float(pk.get("universal_buy_floor", 0.84))
	var lbl: String = str(kd.get("perk_name_en", "Guild Broker Exchange"))
	var bd := Breakdown.new("VIP Broker Exchange")
	bd.base("Finished buy markup", bm_base)
	bd.add(lbl, bm_eff - bm_base)
	return {
		"active": true,
		"dp_mult": dp_mult,
		"bm_eff": bm_eff,
		"universal_buy_floor": ufloor,
		"fee": int(st.fee),
		"access_tier": str(st.access_tier),
		"label": lbl,
		"breakdown": bd,
	}

# --- 7 & 8. Sect Defense (F8), Scripture Intake/Institutions, Study Hall, Archive Shelves -

## Returns `ho_thanh_dai_tran` F8 `def` lift (`max` per region across intact completed monuments, `AC-GP-28`).
## Baseline is `1.20` in defender's seat region (`1.20 -> < 1.28`) and `1.00` in non-seat regions (`1.00 -> < 1.08`).
## Returns `{bonus, def_mult, base_def, active, label, breakdown}`.
static func region_defense_bonus(gd: GameData, db: WorldDB, region_id: String, is_seat: bool = false, base_seat_def: float = 1.20) -> Dictionary:
	var base_def: float = base_seat_def if is_seat else 1.0
	if gd == null or db == null or region_id == "" or db.count(_Catalog.TABLE) == 0:
		return {"bonus": 0.0, "def_mult": base_def, "base_def": base_def, "active": false, "label": "", "breakdown": null}
	var kd: Dictionary = _Catalog.kind_def(gd, "ho_thanh_dai_tran")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var m_def: float = float(pk.get("def_m", 0.08))
	var c_def: float = float(pk.get("def_c", 0.5))
	var best: float = 0.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("kind", "")) != "ho_thanh_dai_tran" or not _Catalog.is_perk_active(gd, rec):
			continue
		if _Catalog.record_region_id(db, rec) != region_id:
			continue
		var b: float = a_cap(true, _Catalog.effective_refinement(gd, rec), m_def, c_def)
		if b > best:
			best = b
	var lbl: String = str(kd.get("perk_name_en", "Script-Banded Bastion Dome"))
	var bd: Breakdown = null
	if best > 0.0:
		bd = Breakdown.new("Regional Defense (F8)")
		bd.base("Seat defense" if is_seat else "Regional defense", base_def)
		bd.add(lbl, best)
	return {"bonus": best, "def_mult": base_def + best, "base_def": base_def, "active": best > 0.0, "label": lbl, "breakdown": bd}

## Returns `tang_kinh_cac` sect-scoped intake tier-roll bonus and Institutions stock/board equivalent
## (`max` across all active `tang_kinh_cac` monuments held by [param sect_id], never summed, `AC-GP-28`).
## Returns `{intake_tier_bonus, institutions_equiv, active, breakdown}`.
static func sect_scripture_bonus(gd: GameData, db: WorldDB, sect_id: String) -> Dictionary:
	if gd == null or db == null or sect_id == "" or db.count(_Catalog.TABLE) == 0:
		return {"intake_tier_bonus": 0.0, "institutions_equiv": 0.0, "active": false, "breakdown": null}
	var kd: Dictionary = _Catalog.kind_def(gd, "tang_kinh_cac")
	var ps: Dictionary = Dictionary(kd.get("per_stage", {}))
	var per_tier: float = float(ps.get("intake_tier_roll", 0.15))
	var per_inst: float = float(ps.get("institutions_equiv", 1.0))
	var best_tier: float = 0.0
	var best_inst: float = 0.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("kind", "")) != "tang_kinh_cac":
			continue
		var s_eff: int = _Catalog.effective_stage(rec)
		if s_eff <= 0:
			continue
		var place: Dictionary = db.peek_record("places", str(rec.get("place_id", "")))
		var prov: Dictionary = _Catalog.resolve_province(db, place, str(rec.get("province_id", "")))
		if _Catalog.gp_holder(db, place, prov, rec) != sect_id:
			continue
		var r_eff: int = _Catalog.effective_refinement(gd, rec)
		var tb: float = l_eff(per_tier, s_eff, r_eff)
		var ib: float = l_eff(per_inst, s_eff, r_eff)
		if tb > best_tier:
			best_tier = tb
		if ib > best_inst:
			best_inst = ib
	var bd: Breakdown = null
	if best_tier > 0.0 or best_inst > 0.0:
		bd = Breakdown.new("Scripture Pavilion (Tàng Kinh Các)")
		bd.add("Intake tier roll", best_tier)
	return {"intake_tier_bonus": best_tier, "institutions_equiv": best_inst, "active": best_tier > 0.0 or best_inst > 0.0, "breakdown": bd}

## Returns `tang_kinh_cac` Grand Archive Study Hall mastery multiplier `1 + A_cap(M=0.25, c_a=0.5) < 1.25` (F5-gated).
## Returns `{mult, bonus, active, fee, access_tier, label, breakdown}`.
static func study_mastery_mult(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {"mult": 1.0, "bonus": 0.0, "active": false, "fee": 0, "access_tier": "none", "label": "", "breakdown": null}
	var st: Dictionary = is_active_perk_enabled(gd, db, player, place_or_id, "tang_kinh_cac", true)
	if not bool(st.active):
		return {"mult": 1.0, "bonus": 0.0, "active": false, "fee": int(st.fee), "access_tier": str(st.access_tier), "label": "", "breakdown": null}
	var kd: Dictionary = _Catalog.kind_def(gd, "tang_kinh_cac")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var bonus: float = a_cap(true, int(st.refinement), float(pk.get("mastery_m", 0.25)), float(pk.get("mastery_c", 0.5)))
	var mult: float = 1.0 + bonus
	var lbl: String = str(kd.get("perk_name_en", "Grand Archive Study Hall"))
	var bd := Breakdown.new("Technique Mastery Speed")
	bd.base("Base mastery multiplier", 1.0)
	bd.mul(lbl, mult)
	return {"mult": mult, "bonus": bonus, "active": true, "fee": int(st.fee), "access_tier": str(st.access_tier), "label": lbl, "breakdown": bd}

## Returns `tang_kinh_cac` extra manual/blueprint shelf slots at [param place_or_id]: `+1` at Stage 3, `+2` at `R >= 4`, hard-capped at `2`.
static func archive_extra_slots(gd: GameData, db: WorldDB, place_or_id: Variant) -> int:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return 0
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	if place.is_empty():
		return 0
	var rec: Dictionary = _Catalog.place_record(db, str(place.get("id", "")))
	if rec.is_empty() or str(rec.get("kind", "")) != "tang_kinh_cac" or not _Catalog.is_perk_active(gd, rec):
		return 0
	var pk: Dictionary = Dictionary(_Catalog.kind_def(gd, "tang_kinh_cac").get("perk", {}))
	var r_eff: int = _Catalog.effective_refinement(gd, rec)
	var base_s: int = int(pk.get("extra_shelf_base", 1))
	var r4_s: int = int(pk.get("extra_shelf_r4", 2))
	var r4_min: int = int(pk.get("extra_shelf_r4_min_r", 4))
	var cap_s: int = int(pk.get("extra_shelf_cap", 2))
	return mini(cap_s, r4_s if r_eff >= r4_min else base_s)

# --- 9. Great Furnace (Đan Lô): Regional CraftEconomy.ps_at & Seat Kiln -------------------

## Returns `dan_lo` regional hall-level equivalent (`max` in [param region_id], `AC-GP-28`) for `CraftEconomy.ps_at` (pill & artifact).
static func region_craft_ps_equiv(gd: GameData, db: WorldDB, region_id: String) -> float:
	if gd == null or db == null or region_id == "" or db.count(_Catalog.TABLE) == 0:
		return 0.0
	var per_ps: float = float(Dictionary(_Catalog.kind_def(gd, "dan_lo").get("per_stage", {})).get("craft_ps_hall_equiv", 1.5))
	var best: float = 0.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("kind", "")) != "dan_lo":
			continue
		var s_eff: int = _Catalog.effective_stage(rec)
		if s_eff <= 0 or _Catalog.record_region_id(db, rec) != region_id:
			continue
		var v: float = l_eff(per_ps, s_eff, _Catalog.effective_refinement(gd, rec))
		if v > best:
			best = v
	return best

## Returns `dan_lo` seat craft bonuses at [param place_or_id] for [param player] (F5-gated, per-use outsider fee):
## - Per-stage lever (`s_eff >= 1`): `craft_divider_pts = +4 * (s + ln(1+R))` into `alchemy_success` / `refining_success` (clamped `[0.05, 0.95]`)
## - Signature Perk (`is_perk_active`):
##   - `fuel_mult_gp = 0.70 + 0.30 / (1 + 0.25(1+R))` (`>= 0.70`) for non-breakthrough Alchemy & bound/Mode-A Refining (`1.0` for Unbound Custom Forging)
##   - `unbound_fuel_cut_bonus = A_cap(M=0.12, c_a=0.5)` (`< 0.12`) added into `fuel_cut_raw` for Unbound Custom Forging (`0.0` for bound ops)
##   - `grade_heat_bonus = A_cap(M=0.08, c_a=0.5)` (`< 0.08`) for Artifact Refining `grade_heat`
##   - `alchemy_rho_bonus = A_cap(M=0.05, c_a=0.5)` (`< 0.05`) for Alchemy surplus `ρ`
## Returns `{active, perk_active, craft_divider_pts, fuel_mult_gp, unbound_fuel_cut_bonus, grade_heat_bonus, alchemy_rho_bonus, fee, holder_id, access_tier, label, breakdown}`.
static func seat_craft_bonus(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_or_id: Variant,
	is_unbound: bool = false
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
		"breakdown": null,
	}
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return neutral
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	if place.is_empty():
		return neutral
	var rec: Dictionary = _Catalog.place_record(db, str(place.get("id", "")))
	if rec.is_empty() or str(rec.get("kind", "")) != "dan_lo":
		return neutral
	var s_eff: int = _Catalog.effective_stage(rec)
	if s_eff <= 0:
		return neutral
	var chk: Dictionary = access_check_lever(gd, db, player, place)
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
			unb_cut = a_cap(true, r_eff, float(pk.get("unbound_fuel_cut_m", 0.12)), float(pk.get("unbound_fuel_cut_c", 0.5)))
		else:
			var f_floor: float = float(pk.get("fuel_floor", 0.70))
			fuel_mult = f_floor + (1.0 - f_floor) * h_red(float(1 + r_eff), float(pk.get("fuel_c", 0.25)))
		gh_bonus = a_cap(true, r_eff, float(pk.get("grade_heat_m", 0.08)), float(pk.get("grade_heat_c", 0.5)))
		rho_bonus = a_cap(true, r_eff, float(pk.get("alchemy_rho_m", 0.05)), float(pk.get("alchemy_rho_c", 0.5)))
	var lbl: String = str(kd.get("perk_name_en", "Earth-Vein Master Kiln")) if perk_on else str(kd.get("name_en", "Great Furnace"))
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
		"breakdown": bd,
	}

# --- 10. Sanctuary (Tĩnh Thất): Scar Protection, Max Grade Lift, Breakthrough Pavilion ---

## Returns `tinh_that` battle-scar density loss multiplier `H_red(E, 0.40)` at [param place_or_id].
static func scar_mult(gd: GameData, db: WorldDB, place_or_id: Variant) -> float:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return 1.0
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	if place.is_empty():
		return 1.0
	var rec: Dictionary = _Catalog.place_record(db, str(place.get("id", "")))
	if rec.is_empty() or str(rec.get("kind", "")) != "tinh_that":
		return 1.0
	var e_val: float = eff_scale_e(gd, rec)
	if e_val <= 0.0:
		return 1.0
	var c_sc: float = float(Dictionary(_Catalog.kind_def(gd, "tinh_that").get("per_stage", {})).get("scar_c", 0.40))
	return h_red(e_val, c_sc)

## Returns `tinh_that` residence `max_grade` lift (`+1` at Stage 1, `+2` at Stage 2+, capped at `5`; honors `grade_realm_min`).
## Returns `{lift, cap, active}`.
static func max_grade_lift(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {"lift": 0, "cap": 5, "active": false}
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	if place.is_empty():
		return {"lift": 0, "cap": 5, "active": false}
	var rec: Dictionary = _Catalog.place_record(db, str(place.get("id", "")))
	if rec.is_empty() or str(rec.get("kind", "")) != "tinh_that":
		return {"lift": 0, "cap": 5, "active": false}
	var s_eff: int = _Catalog.effective_stage(rec)
	if s_eff <= 0:
		return {"lift": 0, "cap": 5, "active": false}
	var ps: Dictionary = Dictionary(_Catalog.kind_def(gd, "tinh_that").get("per_stage", {}))
	var by_s: Array = Array(ps.get("max_grade_by_stage", [1, 2]))
	var cap: int = int(ps.get("max_grade_cap", 5))
	var lift: int = int(by_s[clampi(s_eff - 1, 0, by_s.size() - 1)]) if not by_s.is_empty() else 0
	return {"lift": lift, "cap": cap, "active": lift > 0}

## Computes effective residence `max_grade` at [param place_or_id], applying `tinh_that` lift capped at `5`.
static func effective_max_grade(gd: GameData, db: WorldDB, place_or_id: Variant) -> int:
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	var base_g: int = int(MapWorks.cfg(gd).get("max_grade", {}).get(str(place.get("kind", "")), 1))
	if db == null or db.count(_Catalog.TABLE) == 0 or place.is_empty():
		return base_g
	var ml: Dictionary = max_grade_lift(gd, db, place)
	if not bool(ml.active):
		return base_g
	return mini(int(ml.cap), base_g + int(ml.lift))

## Returns `tinh_that` Still-Mind Breakthrough Pavilion bonus at [param place_or_id] for [param player] (F5-gated;
## free at unheld wild sites like `Place 181`).
## - `q_extras_pp = A_cap(true, R, 3.0, 0.5)` (`< 3.0 pp`; `1.00 pp` at `R = 0`, routed strictly inside `q_extras_ceiling_pp = 10 pp`)
## - `backlash_mult = H_red(1 + R, 0.25)` (`0.80` at `R = 0`, applied to `failure_tam_ma_gain` and qi-deviation chance)
## Returns `{active, q_extras_pp, backlash_mult, fee, holder_id, access_tier, label, breakdown}`.
static func breakthrough_pavilion_bonus(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	var neutral := {
		"active": false,
		"q_extras_pp": 0.0,
		"backlash_mult": 1.0,
		"fee": 0,
		"holder_id": "",
		"access_tier": "none",
		"label": "",
		"breakdown": null,
	}
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return neutral
	var st: Dictionary = is_active_perk_enabled(gd, db, player, place_or_id, "tinh_that", false)
	if not bool(st.active):
		neutral["fee"] = int(st.fee)
		neutral["holder_id"] = str(st.holder_id)
		neutral["access_tier"] = str(st.access_tier)
		return neutral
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
		"breakdown": bd,
	}

## Structured Formula F1 `Breakdown.to_dict()` for stage/refinement step [param e] at [param free_lvl].
static func cost_breakdown(gd: GameData, k: String, e: int, free_lvl: int) -> Dictionary:
	var bd := Breakdown.new("Stage Cost")
	var bc: float = _Catalog.base_cost(gd, k, e)
	bd.base("Base step cost", bc)
	var ts: float = float(_Catalog.constants(gd).get("track_surcharge", 2.0))
	var over: int = maxi(0, e - free_lvl)
	if over > 0:
		bd.mul("Above free level (%d > %d)" % [e, free_lvl], pow(ts, float(over)))
	var guard: int = _Catalog.cost_int_guard(gd)
	bd.clamp_to(0.0, float(guard), "Overflow guard", "ceil")
	var out: Dictionary = bd.to_dict()
	out["total"] = float(_Catalog.stage_cost(gd, k, e, free_lvl))
	return out

## Structured Formula F6 `Breakdown.to_dict()` for repairing [param damaged_stage] at [param free_lvl].
static func repair_cost_breakdown(gd: GameData, k: String, damaged_stage: int, free_lvl: int) -> Dictionary:
	var bd := Breakdown.new("Repair Cost")
	var sc: int = _Catalog.stage_cost(gd, k, damaged_stage, free_lvl)
	var rf: float = float(_Catalog.constants(gd).get("repair_frac", 0.5))
	bd.base("Stage %d cost" % damaged_stage, float(sc))
	bd.mul("Repair fraction", rf)
	var guard: int = _Catalog.cost_int_guard(gd)
	bd.clamp_to(0.0, float(guard), "Overflow guard", "ceil")
	var out: Dictionary = bd.to_dict()
	out["total"] = float(_Sim.repair_cost(gd, k, damaged_stage, free_lvl))
	return out

## Structured Formula F2 `Breakdown.to_dict()` for seasonal upkeep (sect or Earth-discounted player ground).
static func upkeep_breakdown(gd: GameData, k: String, s: int, r: int, is_player_ground: bool, tho_purity: float = 0.0) -> Dictionary:
	var bd := Breakdown.new("Seasonal Upkeep")
	if gd == null or k == "" or s <= 0 or not _Catalog.is_upkept(gd, k):
		bd.base("Permanent (0 upkeep)", 0.0)
		return bd.to_dict()
	var c_base: float = _Catalog.cumulative_base_cost(gd, k, s, r)
	var u_gp: float = float(_Catalog.constants(gd).get("u_gp", 0.005))
	bd.base("Cumulative base cost", c_base)
	bd.mul("Seasonal upkeep rate", u_gp)
	if is_player_ground:
		var cut: float = _Sim.tho_upkeep_cut(gd, tho_purity)
		if cut > 0.0:
			bd.add_pct("Earth purity discount", -cut * 100.0)
		var guard: int = _Catalog.cost_int_guard(gd)
		bd.clamp_to(1.0, float(guard), "Minimum upkeep", "range")
		var out_pg: Dictionary = bd.to_dict()
		out_pg["total"] = float(_Catalog.upkeep_player_ground(gd, k, s, r, tho_purity))
		return out_pg
	var guard_s: int = _Catalog.cost_int_guard(gd)
	bd.clamp_to(0.0, float(guard_s), "Overflow guard", "ceil")
	var out_s: Dictionary = bd.to_dict()
	out_s["total"] = float(_Catalog.upkeep_season(gd, k, s, r))
	return out_s

## Structured Formula F4 per-stage lever breakdown list (`[{id, label_key, value, value_text, aggregation, breakdown, breakdown_steps}]`).
static func lever_breakdowns_for(gd: GameData, db: WorldDB, place: Dictionary, rec: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if gd == null or rec.is_empty():
		return out
	var kind: String = str(rec.get("kind", ""))
	if kind == "":
		return out
	var kd: Dictionary = _Catalog.kind_def(gd, kind)
	var ps: Dictionary = Dictionary(kd.get("per_stage", {}))
	var s_eff: int = _Catalog.effective_stage(rec)
	var r_eff: int = _Catalog.effective_refinement(gd, rec)
	var e_arg: float = eff_scale_e(gd, rec)

	match kind:
		"tu_linh_dai_tran":
			var per: float = float(ps.get("density_d2u", 0.12))
			var val: float = l_eff(per, s_eff, r_eff)
			var bd := _make_lever_bd("Place Density", per, s_eff, r_eff, val)
			out.append(_lever_entry("density_d2u", "gp.lever.density_d2u", val, "+%.2f" % val, "place", bd))
		"linh_mach_cu":
			var per_d: float = float(ps.get("density_d2p", 0.05))
			var val_d: float = l_eff(per_d, s_eff, r_eff)
			out.append(_lever_entry("density_d2p", "gp.lever.density_d2p", val_d, "+%.2f" % val_d, "place", _make_lever_bd("Place Density", per_d, s_eff, r_eff, val_d)))
			var per_e: float = float(ps.get("vein_element_push", 5.0))
			var val_e: float = l_eff(per_e, s_eff, r_eff)
			out.append(_lever_entry("vein_element_push", "gp.lever.vein_element_push", val_e, "+%.1f" % val_e, "place", _make_lever_bd("Vein Element Share", per_e, s_eff, r_eff, val_e)))
		"linh_dien":
			var per_h: float = float(ps.get("herb_out", 150.0))
			var val_h: float = l_eff(per_h, s_eff, r_eff)
			out.append(_lever_entry("herb_out", "gp.lever.herb_out", val_h, "+%.0f" % val_h, "sum", _make_lever_bd("Province Herb Output", per_h, s_eff, r_eff, val_h)))
			var per_c: float = float(ps.get("cap_b", 0.04))
			var val_c: float = l_eff(per_c, s_eff, r_eff)
			out.append(_lever_entry("cap_b", "gp.lever.cap_b", val_c, "+%.1f%%" % (val_c * 100.0), "sum", _make_lever_bd("Population Capacity", per_c, s_eff, r_eff, val_c)))
		"thien_the":
			var per_i: float = float(ps.get("infra", 300.0))
			var val_i: float = l_eff(per_i, s_eff, r_eff)
			out.append(_lever_entry("infra", "gp.lever.infra", val_i, "+%.0f" % val_i, "sum", _make_lever_bd("Province Infrastructure", per_i, s_eff, r_eff, val_i)))
			var tc_c: float = float(ps.get("terrain_cost_c", 0.15))
			var mult_t: float = h_red(e_arg, tc_c)
			var bd_t := Breakdown.new("Mountain Terrain Cost")
			bd_t.base("Base cost multiplier", 1.0)
			if e_arg > 0.0:
				bd_t.mul("Cloud Ladder reduction", mult_t)
			out.append(_lever_entry("terrain_cost", "gp.lever.terrain_cost", mult_t, "×%.3f" % mult_t, "min", bd_t))
		"thuong_hoi_quan":
			var per_iq: float = float(ps.get("infra", 350.0))
			var val_iq: float = l_eff(per_iq, s_eff, r_eff)
			out.append(_lever_entry("infra", "gp.lever.infra", val_iq, "+%.0f" % val_iq, "sum", _make_lever_bd("Province Infrastructure", per_iq, s_eff, r_eff, val_iq)))
			var per_tr: float = float(ps.get("trade_equiv", 0.5))
			var val_tr: float = l_eff(per_tr, s_eff, r_eff)
			out.append(_lever_entry("trade_equiv", "gp.lever.trade_equiv", val_tr, "+%.2f" % val_tr, "max", _make_lever_bd("Trade Track Equivalent", per_tr, s_eff, r_eff, val_tr)))
		"hai_de":
			var per_ih: float = float(ps.get("infra", 400.0))
			var val_ih: float = l_eff(per_ih, s_eff, r_eff)
			out.append(_lever_entry("infra", "gp.lever.infra", val_ih, "+%.0f" % val_ih, "sum", _make_lever_bd("Province Infrastructure", per_ih, s_eff, r_eff, val_ih)))
			var ps_c: float = float(ps.get("port_speed_c", 0.12))
			var mult_p: float = h_red(e_arg, ps_c)
			var bd_p := Breakdown.new("Port Route Time")
			bd_p.base("Base travel time", 1.0)
			if e_arg > 0.0:
				bd_p.mul("Harbour Works speed", mult_p)
			out.append(_lever_entry("port_speed", "gp.lever.port_speed", mult_p, "×%.3f" % mult_p, "min", bd_p))
		"ho_thanh_dai_tran":
			var sc_c: float = float(ps.get("shock_c", 0.25))
			var mult_s: float = h_red(e_arg, sc_c)
			var bd_s := Breakdown.new("Raid & Tide Shock")
			bd_s.base("Base shock damage", 1.0)
			if e_arg > 0.0:
				bd_s.mul("Warding Wall mitigation", mult_s)
			out.append(_lever_entry("shock_reduction", "gp.lever.shock_reduction", mult_s, "×%.3f" % mult_s, "min", bd_s))
			var per_m: float = float(ps.get("military_equiv", 0.5))
			var val_m: float = l_eff(per_m, s_eff, r_eff)
			out.append(_lever_entry("military_equiv", "gp.lever.military_equiv", val_m, "+%.2f" % val_m, "max", _make_lever_bd("Military Track Equivalent", per_m, s_eff, r_eff, val_m)))
		"tang_kinh_cac":
			var per_in: float = float(ps.get("intake_tier_roll", 0.15))
			var val_in: float = l_eff(per_in, s_eff, r_eff)
			out.append(_lever_entry("intake_tier_roll", "gp.lever.intake_tier_roll", val_in, "+%.2f" % val_in, "max", _make_lever_bd("Disciple Intake Tier", per_in, s_eff, r_eff, val_in)))
			var per_inst: float = float(ps.get("institutions_equiv", 1.0))
			var val_inst: float = l_eff(per_inst, s_eff, r_eff)
			out.append(_lever_entry("institutions_equiv", "gp.lever.institutions_equiv", val_inst, "+%.2f" % val_inst, "max", _make_lever_bd("Institutions Equivalent", per_inst, s_eff, r_eff, val_inst)))
		"dan_lo":
			var per_cp: float = float(ps.get("craft_ps_hall_equiv", 1.5))
			var val_cp: float = l_eff(per_cp, s_eff, r_eff)
			out.append(_lever_entry("craft_ps_hall_equiv", "gp.lever.craft_ps_hall_equiv", val_cp, "+%.2f" % val_cp, "max", _make_lever_bd("Craft Hall Equivalent", per_cp, s_eff, r_eff, val_cp)))
			var div: float = maxf(1.0, float(ps.get("seat_craft_divider", 4.0)))
			var seat_b: float = e_arg / div
			var bd_sc := Breakdown.new("Seat Craft Bonus")
			bd_sc.base("Effective stage scale", e_arg)
			bd_sc.mul("Seat craft divider", 1.0 / div)
			out.append(_lever_entry("seat_craft_divider", "gp.lever.seat_craft_divider", seat_b, "+%.2f" % seat_b, "place", bd_sc))
		"tinh_that":
			var sc2_c: float = float(ps.get("scar_c", 0.40))
			var mult_sc: float = h_red(e_arg, sc2_c)
			var bd_sc2 := Breakdown.new("Breakthrough Scar Risk")
			bd_sc2.base("Base scar severity", 1.0)
			if e_arg > 0.0:
				bd_sc2.mul("Sanctuary calm", mult_sc)
			out.append(_lever_entry("scar_reduction", "gp.lever.scar_reduction", mult_sc, "×%.3f" % mult_sc, "place", bd_sc2))
			var mg_arr: Array = Array(ps.get("max_grade_by_stage", [1, 2]))
			var lift: int = 0
			if s_eff >= 1 and not mg_arr.is_empty():
				lift = int(mg_arr[clampi(s_eff - 1, 0, mg_arr.size() - 1)])
			var bd_mg := Breakdown.new("Abode Max Grade Lift")
			bd_mg.base("Stage %d max grade lift" % s_eff, float(lift))
			bd_mg.clamp_to(0.0, float(ps.get("max_grade_cap", 5)), "Max grade ceiling", "ceil")
			out.append(_lever_entry("max_grade_lift", "gp.lever.max_grade_lift", float(lift), "+%d" % lift, "place", bd_mg))
	return out

static func _make_lever_bd(title: String, per_stage: float, s_eff: int, r_eff: int, val: float) -> Breakdown:
	var bd := Breakdown.new(title)
	bd.base("Per stage", per_stage)
	var scale_f: float = float(s_eff) + (log(1.0 + float(r_eff)) if s_eff > 0 else 0.0)
	bd.mul("Stage scale (s + ln(1+R))", scale_f)
	bd.total = val
	return bd

static func _lever_entry(id: String, label_key: String, value: float, value_text: String, aggregation: String, bd: Breakdown) -> Dictionary:
	var d: Dictionary = bd.to_dict()
	return {
		"id": id,
		"label_key": label_key,
		"value": value,
		"value_text": value_text,
		"aggregation": aggregation,
		"breakdown": d,
		"breakdown_steps": Array(d.get("steps", [])).duplicate(true),
	}

## Structured Formula F4 Signature Landmark Perk `Breakdown.to_dict()` (live at `r_eff` or preview at `R = 0`).
static func perk_breakdown_for(gd: GameData, kind: String, rec: Dictionary = {}, preview_at_completion: bool = false) -> Dictionary:
	if gd == null or kind == "":
		return Breakdown.new("Signature Perk").to_dict()
	var kd: Dictionary = _Catalog.kind_def(gd, kind)
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var pname: String = str(pk.get("name_en", kind))
	var active: bool = _Catalog.is_perk_active(gd, rec) if not rec.is_empty() else false
	var use_active: bool = active or preview_at_completion
	var r_eff: int = _Catalog.effective_refinement(gd, rec) if active else 0
	var bd := Breakdown.new(pname)

	match kind:
		"tu_linh_dai_tran":
			var cap_lift: float = a_cap(use_active, r_eff, float(pk.get("settled_density_cap_m", 0.30)), float(pk.get("settled_density_cap_c", 0.5)))
			var arr_mult: float = h_red(float(1 + r_eff), float(pk.get("layer1_array_upkeep_c", 0.20))) if use_active else 1.0
			bd.base("Settled density cap", 1.80)
			bd.add("Qi Spiral Convergence lift", cap_lift)
			bd.clamp_to(0.0, 2.10, "Asymptotic cap (< 2.10)", "ceil")
			bd.mul("Tụ Linh Trận yearly upkeep multiplier", arr_mult)
		"linh_mach_cu":
			var fit_c: float = float(pk.get("herb_fit_cm", 0.25))
			var drain_mult: float = h_red(float(1 + r_eff), float(pk.get("reserve_drain_c", 0.25))) if use_active else 1.0
			bd.base("Herb fit miss divisor (1 + c*(1+R))", 1.0 + fit_c * float(1 + r_eff))
			bd.mul("Reserve drain multiplier (excl. spirit stone mines)", drain_mult)
		"linh_dien":
			var bl_mult: float = h_red(float(1 + r_eff), float(pk.get("blight_c", 0.40))) if use_active else 1.0
			var age_b: float = a_cap(use_active, r_eff, float(pk.get("field_age_m", 0.10)), float(pk.get("field_age_c", 0.5)))
			bd.base("Blight loss multiplier", bl_mult)
			bd.add("Private spirit field age boost", age_b)
		"thien_the":
			var hz_mult: float = h_red(float(1 + r_eff), float(pk.get("hazard_c", 0.30))) if use_active else 1.0
			var eta_b: float = a_cap(use_active, r_eff, float(pk.get("arrival_eta_m", 0.20)), float(pk.get("arrival_eta_c", 0.5)))
			bd.base("Mountain hazard multiplier", hz_mult)
			bd.add("Arrival ETA bonus", eta_b)
		"thuong_hoi_quan":
			var slip_mult: float = h_red(float(1 + r_eff), float(pk.get("slip_dp_c", 0.35))) if use_active else 1.0
			var bm_floor: float = float(pk.get("bm_floor", 1.30))
			var bm_base: float = float(pk.get("bm_base", 1.50))
			var bm_c: float = float(pk.get("bm_c", 0.25))
			var bm_eff: float = bm_floor + (bm_base - bm_floor) * h_red(float(1 + r_eff), bm_c) if use_active else bm_base
			bd.base("Slippage multiplier", slip_mult)
			bd.mul("Broker margin (floor 1.30, buy floor 0.84)", bm_eff)
		"hai_de":
			var ph_mult: float = h_red(float(1 + r_eff), float(pk.get("port_hazard_c", 0.35))) if use_active else 1.0
			var wt_mult: float = h_red(float(1 + r_eff), float(pk.get("water_tau_c", 0.25))) if use_active else 1.0
			bd.base("Port hazard multiplier", ph_mult)
			bd.mul("Water trade tau multiplier", wt_mult)
		"ho_thanh_dai_tran":
			var def_b: float = a_cap(use_active, r_eff, float(pk.get("def_m", 0.08)), float(pk.get("def_c", 0.5)))
			var sb_mult: float = h_red(float(1 + r_eff), float(pk.get("setback_c", 0.50))) if use_active else 1.0
			bd.base("Seat defense bonus", def_b)
			bd.mul("Province setback multiplier", sb_mult)
		"tang_kinh_cac":
			var mas_b: float = a_cap(use_active, r_eff, float(pk.get("mastery_m", 0.25)), float(pk.get("mastery_c", 0.5)))
			var extra_s: int = int(pk.get("extra_shelf_r4", 2)) if r_eff >= int(pk.get("extra_shelf_r4_min_r", 4)) else int(pk.get("extra_shelf_base", 1))
			bd.base("Study mastery bonus", mas_b)
			bd.add("Extra archive shelf slots", float(extra_s if use_active else 0))
		"dan_lo":
			var f_floor: float = float(pk.get("fuel_floor", 0.70))
			var f_mult: float = f_floor + (1.0 - f_floor) * h_red(float(1 + r_eff), float(pk.get("fuel_c", 0.25))) if use_active else 1.0
			var g_heat: float = a_cap(use_active, r_eff, float(pk.get("grade_heat_m", 0.08)), float(pk.get("grade_heat_c", 0.5)))
			var rho_b: float = a_cap(use_active, r_eff, float(pk.get("alchemy_rho_m", 0.05)), float(pk.get("alchemy_rho_c", 0.5)))
			bd.base("Fuel multiplier (floor 0.70, Unbound < 0.40 cut)", f_mult)
			bd.add("Grade heat bonus", g_heat)
			bd.add("Alchemy rho bonus", rho_b)
		"tinh_that":
			var q_pp: float = a_cap(use_active, r_eff, float(pk.get("q_extras_pp_m", 3.0)), float(pk.get("q_extras_c", 0.5)))
			var bl_m: float = h_red(float(1 + r_eff), float(pk.get("backlash_c", 0.25))) if use_active else 1.0
			bd.base("Breakthrough q_extras (+pp inside 10 pp cap)", q_pp)
			bd.clamp_to(0.0, 10.0, "q_extras ceiling (10 pp)", "ceil")
			bd.mul("Backlash multiplier", bl_m)
	return bd.to_dict()

## Structured Formula F5 outsider fee `Breakdown.to_dict()`.
static func fee_breakdown_for(gd: GameData, player: Character, kind: String, chk: Dictionary) -> Dictionary:
	var bd := Breakdown.new("Outsider Access Fee")
	var tier: String = str(chk.get("access_tier", "none"))
	var fee: int = int(chk.get("fee", 0))
	if tier != "outsider" or fee <= 0:
		bd.base("Access tier (%s)" % tier, 0.0)
		return bd.to_dict()
	var kd: Dictionary = _Catalog.kind_def(gd, kind)
	var c: Dictionary = _Catalog.constants(gd)
	var fee_base: int = int(kd.get("fee_base", 0))
	var r_scales: Array = c.get("realm_fee_scale", [1, 5, 30, 150, 750])
	var r_idx: int = clampi(player.realm_index if player != null else 0, 0, r_scales.size() - 1)
	var r_scale: float = float(r_scales[r_idx])
	var o_dial: int = int(chk.get("open_dial", 2))
	var o_mults: Array = c.get("openness_fee_mult", [0.0, 2.0, 1.5, 1.2, 1.0])
	var o_mult: float = float(o_mults[clampi(o_dial, 1, o_mults.size() - 1)])
	var st: float = float(chk.get("standing", 0.0))
	var friendly_st: float = float(c.get("friendly_standing", 40))
	var st_disc: float = float(c.get("standing_discount_friendly", 0.5))
	var st_slope: float = float(c.get("standing_slope", 0.002))
	var st_mult: float = st_disc if st >= friendly_st else (1.0 - st_slope * st)
	bd.base("Base fee", float(fee_base))
	bd.mul("Realm fee scale", r_scale)
	bd.mul("Openness O%d multiplier" % o_dial, o_mult)
	bd.mul("Standing multiplier (St %.0f)" % st, st_mult)
	bd.clamp_to(1.0, INF, "Minimum outsider fee", "floor")
	var out: Dictionary = bd.to_dict()
	out["total"] = float(fee)
	return out

## Structured Formula F6 setback probability `Breakdown.to_dict()` for [param province_id].
static func setback_breakdown_for(gd: GameData, db: WorldDB, province_id: String, cause: String = "beast_tide") -> Dictionary:
	var bd := Breakdown.new("Setback Risk")
	if gd == null:
		return bd.to_dict()
	var c: Dictionary = _Catalog.constants(gd)
	var p_base: float = float(Dictionary(c.get("p_base", {})).get(cause, 0.25))
	var prov: Dictionary = db.peek_record(Provinces.TABLE, province_id) if (db != null and province_id != "") else {}
	var wall_lvl: int = _Sim.wall_level_in_province(gd, prov)
	var wall_k: float = float(c.get("wall_setback_k", 0.20))
	var wall_mult: float = 1.0 / (1.0 + wall_k * float(maxi(0, wall_lvl)))
	var ward_f: float = _Sim.ward_factor_in_province(gd, db, province_id)
	bd.base("Base setback chance (%s)" % cause, p_base)
	if wall_lvl > 0:
		bd.mul("Province warding walls (lv %d)" % wall_lvl, wall_mult)
	if ward_f < 1.0:
		bd.mul("Warding Wall monument dome", ward_f)
	bd.clamp_to(0.0, 1.0, "Probability bounds", "range")
	return bd.to_dict()
