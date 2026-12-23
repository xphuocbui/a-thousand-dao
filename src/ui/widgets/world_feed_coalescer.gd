extends RefCounted
## Pure presentation helpers for `ObserverWorldPulseDock` (`P2-4`, `P2-7`):
## coalesces same-year, same-season, same-sect fall/shatter/ruin cascade rows into one summary row
## with an additive `ripple_count`, and formats compact trade volume with localized units
## (`"SS"` in EN, `"LT"` in VI).


## Returns true when a feed entry represents a sect fall, ruin formation, shatter decree,
## or power-shift cascade echo that should coalesce under a single summary row.
static func is_fall_cascade(item: Dictionary) -> bool:
	var ev_type: String = str(item.get("event_type", "")).strip_edges().to_lower()
	var op_s: String = str(item.get("op", "")).strip_edges().to_lower()
	var tkey: String = str(item.get("text_key", "")).strip_edges().to_lower()
	if ev_type in ["sect_fallen", "ruin_formed", "great_power_shift"]:
		return true
	if ev_type == "divine_intervention" and op_s == "shatter_sect":
		return true
	if tkey == "history.sect_fallen":
		return true
	var sum_f: String = TextNorm.fold(str(item.get("summary", "")))
	return (
		sum_f.contains("shattered into permanent ruin")
		or sum_f.contains("collapsed and fell into ruin")
		or sum_f.contains("vanished from active politics")
		or sum_f.contains("cham dut ton tai")
		or sum_f.contains("di tich the luong")
		or sum_f.contains("diet vong")
	)


## Collapses same-year, same-season, same-sect fall/shatter cascade rows into one row,
## preserving order and storing the merged extra row count in `ripple_count`.
static func coalesce_rows(rows: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var group_idx: Dictionary = {}
	for raw in rows:
		if not (raw is Dictionary):
			continue
		var d: Dictionary = (raw as Dictionary).duplicate(true)
		if is_fall_cascade(d):
			var yr: int = int(d.get("year", 0))
			var sn: int = int(d.get("season", 0))
			var g_key: String = ""
			var sids: Array = Array(d.get("sect_ids", []))
			if not sids.is_empty() and str(sids[0]).strip_edges() != "":
				g_key = "%d:%d:sect:%s" % [yr, sn, str(sids[0]).strip_edges()]
			elif str(d.get("place_id", "")).strip_edges() != "":
				g_key = "%d:%d:place:%s" % [yr, sn, str(d.get("place_id", "")).strip_edges()]
			elif str(d.get("place_name", "")).strip_edges() != "":
				g_key = "%d:%d:pn:%s" % [yr, sn, TextNorm.fold(str(d.get("place_name", "")))]
			if g_key != "":
				if group_idx.has(g_key):
					var kept: Dictionary = out[int(group_idx[g_key])]
					kept["ripple_count"] = int(kept.get("ripple_count", 0)) + 1 + int(d.get("ripple_count", 0))
					continue
				group_idx[g_key] = out.size()
		out.append(d)
	return out


## Formats compact continental trade volume using the active locale's Spirit Stone unit
## (`"SS"` in EN, `"LT"` in VI via `ui.pulse.trade_unit`).
static func format_trade_compact(val: float, loc: Loc = null) -> String:
	var unit: String = "SS"
	if loc != null:
		if loc.has_key("ui.pulse.trade_unit"):
			unit = loc.t("ui.pulse.trade_unit")
		elif loc.active_locale().begins_with("vi"):
			unit = "LT"
	var av: float = absf(val)
	if av >= 1_000_000.0:
		return "%.1fM %s" % [val / 1_000_000.0, unit]
	if av >= 1_000.0:
		return "%.1fk %s" % [val / 1_000.0, unit]
	return "%d %s" % [roundi(val), unit]


## Merges missing subject portrait metadata from a CharacterWindow sheet [param view]
## onto [param tree_v2]`["subject"]` so `LineageTreeCanvas` matches the header portrait 1:1.
static func merge_subject_portrait(tree_v2: Dictionary, view: Dictionary, realm_idx: int) -> Dictionary:
	var td: Dictionary = tree_v2.duplicate(true)
	var sid: String = str(view.get("id", "")).strip_edges()
	if sid == "":
		return td
	var person_d: Dictionary = view.get("person", {}) as Dictionary if view.get("person") is Dictionary else {}
	var age_v: float = float(view.get("age", person_d.get("age", 28.0)))
	var life_v: float = float(view.get("lifespan", 0.0))
	var sex_raw: String = str(view.get("sex", view.get("gender", person_d.get("sex", person_d.get("gender", ""))))).strip_edges()
	var low_s: String = sex_raw.to_lower()
	var norm_sex: String = "f" if low_s in ["f", "female", "nu", "nữ", "woman", "girl"] else "m"
	var pf_out: Dictionary = {}
	for src_d in [view, person_d]:
		for pk in ["portrait_fields", "portrait"]:
			var pv: Variant = (src_d as Dictionary).get(pk, null)
			if pv is Dictionary and not (pv as Dictionary).is_empty():
				pf_out = (pv as Dictionary).duplicate(false)
				break
		if not pf_out.is_empty():
			break
	if pf_out.is_empty() and (sex_raw != "" or str(view.get("cast", view.get("cast_key", ""))).strip_edges() != ""):
		var look_s: String = str(view.get("look", "")).strip_edges()
		if look_s == "":
			look_s = "elder" if (life_v > 0.0 and age_v / life_v >= 0.92) else ("youth" if age_v < 24.0 else "prime")
		var role_s: String = str(view.get("role", view.get("rank", ""))).strip_edges().to_lower()
		var dress_s: String = str(view.get("dress", "")).strip_edges()
		if dress_s == "":
			dress_s = "sect" if (str(view.get("sect", view.get("sect_name", ""))).strip_edges() != "" or role_s != "") else "loose"
		pf_out = {"id": sid, "cast": str(view.get("cast", view.get("cast_key", ""))).strip_edges(), "sex": norm_sex, "look": look_s, "dress": dress_s, "tier": str(view.get("tier", "high" if realm_idx >= 2 else "low")).strip_edges(), "realm": maxi(0, realm_idx), "age": int(age_v)}
	var stub: Dictionary = {"id": sid, "name": str(view.get("name", sid)), "alive": bool(view.get("alive", true)), "realm_index": realm_idx, "realm_label": str(view.get("realm_label", "")), "sect_name": str(view.get("sect_name", "")), "sex": norm_sex if sex_raw != "" else str(pf_out.get("sex", "")), "gender": str(view.get("gender", person_d.get("gender", ""))), "age": int(age_v), "cast_key": str(view.get("cast", view.get("cast_key", pf_out.get("cast", "")))), "portrait_fields": pf_out, "portrait": pf_out.duplicate(false)}
	var subj_v: Variant = td.get("subject", null)
	if not (subj_v is Dictionary) or (subj_v as Dictionary).is_empty():
		td["subject"] = stub
	else:
		var subj_d: Dictionary = (subj_v as Dictionary).duplicate(true)
		for sk in stub:
			var cur_v: Variant = subj_d.get(sk, null)
			if cur_v == null or (cur_v is String and str(cur_v).strip_edges() == "") or (cur_v is Dictionary and (cur_v as Dictionary).is_empty()):
				subj_d[sk] = stub[sk]
		td["subject"] = subj_d
	return td
