class_name HerbFit
extends RefCounted

## Herb fit (design/gdd/travel-map.md rule 18, Formula G): how well a herb grows at a place.
## fit = f_e * f_T * f_R * f_D, with f_e = e_floor + (1 - e_floor) * min(1, s'_e / s_full) on the place's share of the
## herb's element (layer pushes included), f_T = clamp(1 - max(0, |T - T_i| - tol_T) / fall_T, 0, 1) on the temperature
## index (f_R the same on rainfall), and f_D = min(1, D / D_need)^2 by the herb's rarity. Growth runs at g_max * fit;
## below plant_floor the herb cannot be planted, but one already in the ground keeps growing at g_max * fit (AC-TM-74). A place without qi or climate (the old generated world) grows at x1.
##
## Data: items_herbs.json "fit" (the keys) and each herb's temp_ideal, temp_tol, rain_ideal, rain_tol (first guesses);
## world_map.json "climate_index" turns degrees and millimetres into the 0-100 indexes.
##
## Usage:
## [codeblock]
## var f: Dictionary = HerbFit.fit(gd, gd.herb("hoa_linh_chi"), place)
## print(f.fit, " ", f.label, " ", f.lines)
## [/codeblock]

const HERBS_FILE := "items_herbs"


static func _cfg(gd: GameData) -> Dictionary:
	return gd.file(HERBS_FILE).get("fit", {})


## The temperature and rainfall indexes (0-100) of [param place] ({} without climate).
static func climate(gd: GameData, place: Dictionary) -> Dictionary:
	if not place.has("temp_c") or not place.has("rain_mm"):
		return {}
	var ci: Dictionary = gd.file(LandQi.DATA_FILE).get("climate_index", {"t_c": [-20.0, 30.0], "r_mm": [0.0, 4000.0]})
	var t: Array = ci.t_c
	var r: Array = ci.r_mm
	return {
		"T": clampf((float(place.temp_c) - float(t[0])) / (float(t[1]) - float(t[0])) * 100.0, 0.0, 100.0),
		"R": clampf((float(place.rain_mm) - float(r[0])) / (float(r[1]) - float(r[0])) * 100.0, 0.0, 100.0)
	}


static func _band(x: float, ideal: float, tol: float, fall: float) -> float:
	return clampf(1.0 - maxf(0.0, absf(x - ideal) - tol) / fall, 0.0, 1.0)


static func _herb_elements(herb: Dictionary) -> Array:
	var els_v: Variant = herb.get("elements", null)
	if els_v is Array and not (els_v as Array).is_empty():
		return els_v as Array
	var e0: String = str(herb.get("element", ""))
	return [e0] if e0 != "" else []


static func _density_factor(cfg: Dictionary, herb: Dictionary, d_eff: float) -> Array:
	var needs: Array = cfg.get("density_need_by_rarity", [0, 0, 0, 1.0, 1.2, 1.5, 1.8])
	var need: float = float(needs[clampi(int(herb.get("rarity", 1)), 0, needs.size() - 1)])
	return [need, 1.0 if need <= 0.0 else pow(minf(1.0, d_eff / need), 2.0)]


static func _label_from_cfg(cfg: Dictionary, f: float) -> String:
	for b in cfg.get("labels", [[0.8, "excellent"], [0.6, "good"], [0.4, "fair"], [0.2, "poor"]]):
		if f >= float(b[0]):
			return str(b[1])
	return "unplantable"


## Numeric fast path for Formula G: computes raw `f = f_e * f_t * f_r * f_d` (or -1.0 when qi is empty or herb has no
## temp_ideal), skipping all string formatting and label lookups. Matches `fit().fit` bit-for-bit (and `snappedf(f, 0.01)`).
static func fit_value(
	cfg: Dictionary, herb: Dictionary, qi: Dictionary, cl_t: float, cl_r: float, d_eff: float, l3_pushes: Dictionary
) -> float:
	if qi.is_empty() or not herb.has("temp_ideal"):
		return -1.0
	var shares: Dictionary = qi.get("shares", {})
	var variants: Dictionary = qi.get("variants", {})
	var e_floor: float = float(cfg.get("elem_floor", 0.3))
	var s_full_base: float = float(cfg.get("elem_full_share", 40.0))
	var s_full_var: float = float(cfg.get("elem_full_share_variant", 20.0))
	var has_pushes: bool = not l3_pushes.is_empty()
	var f_e: float = -1.0
	for el_v in _herb_elements(herb):
		var el: String = str(el_v)
		var is_base: bool = shares.has(el)
		var sh_v: float = (
			(float(shares[el]) if is_base else float(variants.get(el, 0.0)))
			+ (float(l3_pushes.get(el, 0.0)) if has_pushes else 0.0)
		)
		f_e = maxf(f_e, e_floor + (1.0 - e_floor) * minf(1.0, sh_v / (s_full_base if is_base else s_full_var)))
	if f_e < 0.0:
		f_e = e_floor
	var fall: float = float(cfg.get("fall", 30.0))
	var f_t: float = _band(cl_t, float(herb.temp_ideal), float(herb.temp_tol), fall)
	var f_r: float = _band(cl_r, float(herb.rain_ideal), float(herb.rain_tol), fall)
	return f_e * f_t * f_r * float(_density_factor(cfg, herb, d_eff)[1])


## Formula G at [param place] for [param herb] (an items_herbs.json template): {fit, growth, plantable, label, lines}.
## Pass [param db] to include completed `linh_mach_cu` Living Vein Irrigation (`D_miss(fit, 0.25, 1 + R)`).
static func fit(gd: GameData, herb: Dictionary, place: Dictionary, db: WorldDB = null) -> Dictionary:
	var cfg: Dictionary = _cfg(gd)
	var qi: Dictionary = place.get("qi", {})
	var cl: Dictionary = climate(gd, place)
	if qi.is_empty() or cl.is_empty() or not herb.has("temp_ideal"):
		return {
			"fit": -1.0,
			"growth": 1.0,
			"plantable": true,
			"label": "",
			"lines": ["no land qi here: grows as it always has"]
		}
	var shares: Dictionary = qi.get("shares", {})
	var variants: Dictionary = qi.get("variants", {})
	var e_floor: float = float(cfg.get("elem_floor", 0.3))
	var s_full_base: float = float(cfg.get("elem_full_share", 40.0))
	var s_full_var: float = float(cfg.get("elem_full_share_variant", 20.0))
	var l3_items: Array = LandQi.active_layer3(qi) if qi.has("layer3") else []
	var l3_d: float = LandQi.layer3_density(gd, qi) if not l3_items.is_empty() else 0.0
	var e: String = str(herb.get("element", ""))
	var share: float = 0.0
	var f_e: float = -1.0
	var els_arr: Array = _herb_elements(herb)
	for el_v in els_arr:
		var el: String = str(el_v)
		var is_base: bool = shares.has(el)
		var sh_v: float = float(shares[el]) if is_base else float(variants.get(el, 0.0))
		for item in l3_items:
			sh_v += float(item.get("push", {}).get(el, 0.0))
		var fe_c: float = e_floor + (1.0 - e_floor) * minf(1.0, sh_v / (s_full_base if is_base else s_full_var))
		if fe_c > f_e:
			e = el
			share = sh_v
			f_e = fe_c
	if f_e < 0.0:
		f_e = e_floor
	var fall: float = float(cfg.get("fall", 30.0))
	var cl_t: float = float(cl.T)
	var cl_r: float = float(cl.R)
	var f_t: float = _band(cl_t, float(herb.temp_ideal), float(herb.temp_tol), fall)
	var f_r: float = _band(cl_r, float(herb.rain_ideal), float(herb.rain_tol), fall)
	var d: float = LandQi.effective_base_density(place) + l3_d
	var df: Array = _density_factor(cfg, herb, d)
	var need: float = float(df[0])
	var f_d: float = float(df[1])
	var f: float = f_e * f_t * f_r * f_d
	var lines: Array = [
		"element %s share %.0f -> x%.2f" % [e, share, f_e],
		"temperature %.0f (ideal %d +/- %d) -> x%.2f" % [cl_t, int(herb.temp_ideal), int(herb.temp_tol), f_t],
		"rainfall %.0f (ideal %d +/- %d) -> x%.2f" % [cl_r, int(herb.rain_ideal), int(herb.rain_tol), f_r],
	]
	if need > 0.0:
		lines.append("density %.2f (needs %.1f) -> x%.2f" % [d, need, f_d])
	if db != null and db.count(GreatProjects.TABLE) > 0:
		var match_el: String = e
		if not els_arr.is_empty():
			var ve: String = GreatProjects.vein_element_for_place(
				gd, db, place, GreatProjects.place_record(db, str(place.get("id", "")))
			)
			if ve != "" and els_arr.has(ve):
				match_el = ve
		var gp_hf: Dictionary = GreatProjects.herb_fit_apply(gd, db, place, f, match_el)
		if bool(gp_hf.active):
			f = float(gp_hf.fit)
			lines.append("%s -> fit %.3f" % [str(gp_hf.label), f])
	return {
		"fit": f,
		"growth": float(cfg.get("growth_max", 1.2)) * f,
		"plantable": f >= float(cfg.get("plant_floor", 0.2)),
		"label": _label_from_cfg(cfg, f),
		"lines": lines
	}


## Formula G's word for a fit (each band includes its lower bound).
static func label(gd: GameData, f: float) -> String:
	return _label_from_cfg(_cfg(gd), f)
