extends RefCounted
## Read-only Great Projects (#49) projections (ADR-0006, ADR-0013).
##
## Extracted read-only collaborator behind [GameQuery]. Holds zero `static var` mutable caches
## (ADR-0006, AC-GL-30) and zero back-references to [GameQuery] or [GameSession].

const _QCommon := preload("res://src/gameplay/session/query_common.gd")
const _GpCatalog := preload("res://src/gameplay/world/great_projects_catalog.gd")
const _TU_LINH_ACCESS_MAP := {
	"own_ground": "own_ground",
	"member": "member",
	"patron": "patron",
	"honored": "honored",
	"unheld": "honored",
	"outsider": "outsider_pass",
}


## Shared localized Wonder name & lore resolver keyed strictly by `(continent_id, kind)` so a
## different project kind built at the same place never inherits another kind's custom Wonder name
## or lore. Checks active [Loc] Tier-2 overlays (`great_projects_overrides`, `great_projects`)
## first, then record/catalog custom Wonder fields, then generic kind names. Pure read-only.
static func resolve_wonder_identity(gd: GameData, rec: Dictionary, loc: Variant = null) -> Dictionary:
	var cid: int = int(rec.get("continent_id", -1))
	var kind: String = str(rec.get("kind", "")).strip_edges()
	var doc: Dictionary = _GpCatalog._cfg_or_disk(gd)
	var kd: Dictionary = Dictionary(Dictionary(doc.get("kinds", {})).get(kind, {})) if kind != "" else {}
	var sp: Dictionary = _GpCatalog.starting_project_entry(gd, cid, kind) if (cid >= 0 and kind != "") else {}

	var kind_en: String = str(kd.get("name_en", kd.get("name", kind))).strip_edges() if kind != "" else ""
	var kind_vi: String = str(kd.get("name_vi", "")).strip_edges() if kind != "" else ""
	var desc_en: String = str(kd.get("desc_en", kd.get("desc", ""))).strip_edges() if kind != "" else ""
	var desc_vi: String = str(kd.get("desc_vi", "")).strip_edges() if kind != "" else ""

	var c_en: String = str(rec.get("custom_name_en", "")).strip_edges()
	if c_en == "":
		c_en = str(sp.get("custom_name_en", "")).strip_edges()
	var c_vi: String = str(rec.get("custom_name_vi", "")).strip_edges()
	if c_vi == "":
		c_vi = str(sp.get("custom_name_vi", "")).strip_edges()
	var l_en: String = str(rec.get("lore_en", "")).strip_edges()
	if l_en == "":
		l_en = str(sp.get("lore_en", "")).strip_edges()
	var l_vi: String = str(rec.get("lore_vi", "")).strip_edges()
	if l_vi == "":
		l_vi = str(sp.get("lore_vi", "")).strip_edges()

	var raw_locale: String = ""
	var loc_obj: Object = loc as Object if (loc != null and loc is Object) else null
	if loc_obj != null and loc_obj.has_method(&"active_locale"):
		raw_locale = str(loc_obj.call(&"active_locale"))
	elif loc is String:
		raw_locale = str(loc)
	var is_pseudo: bool = raw_locale == "en-x-pseudo"
	var lang: String = (
		"en" if is_pseudo else raw_locale.strip_edges().to_lower().get_slice("_", 0).get_slice("-", 0)
	)
	if lang == "":
		lang = "en"

	var ov_name: String = ""
	var ov_lore: String = ""
	if loc_obj != null and loc_obj.has_method(&"resolve_optional_data") and cid >= 0 and kind != "":
		var ov_keys: Array[String] = ["%d:%s" % [cid, kind], "wonder.%d.%s" % [cid, kind]]
		for dom in ["great_projects_overrides", "great_projects"]:
			for okey in ov_keys:
				if ov_name == "":
					var nm_hit: String = str(loc_obj.call(&"resolve_optional_data", dom, okey, "name")).strip_edges()
					if nm_hit != "" and not nm_hit.begins_with("[MISSING:"):
						ov_name = nm_hit
				if ov_lore == "":
					var lr_hit: String = str(loc_obj.call(&"resolve_optional_data", dom, okey, "lore")).strip_edges()
					if lr_hit != "" and not lr_hit.begins_with("[MISSING:"):
						ov_lore = lr_hit
			if ov_name != "" and ov_lore != "":
				break

	var has_custom_name: bool = ov_name != "" or c_en != "" or c_vi != ""
	var has_custom_lore: bool = ov_lore != "" or l_en != "" or l_vi != ""

	var display_name: String = ""
	if ov_name != "":
		display_name = ov_name
	elif c_en != "" or c_vi != "":
		var c_map := {"en": c_en, "vi": c_vi}
		display_name = str(c_map.get(lang, "")).strip_edges()
		if display_name == "":
			display_name = c_en if c_en != "" else c_vi
		if is_pseudo and loc_obj != null and loc_obj.has_method(&"pseudo_transform"):
			display_name = str(loc_obj.call(&"pseudo_transform", display_name))
	elif kind != "":
		if loc_obj != null and loc_obj.has_method(&"has_key") and loc_obj.has_method(&"t"):
			var k_po: String = "gp.kind.%s.name" % kind
			if bool(loc_obj.call(&"has_key", k_po)):
				display_name = str(loc_obj.call(&"t", k_po)).strip_edges()
		if display_name == "":
			var k_map := {"en": kind_en, "vi": kind_vi}
			display_name = str(k_map.get(lang, "")).strip_edges()
			if display_name == "":
				display_name = kind_en if kind_en != "" else kind

	var display_lore: String = ""
	if ov_lore != "":
		display_lore = ov_lore
	elif l_en != "" or l_vi != "":
		var l_map := {"en": l_en, "vi": l_vi}
		display_lore = str(l_map.get(lang, "")).strip_edges()
		if display_lore == "":
			display_lore = l_en if l_en != "" else l_vi
		if is_pseudo and loc_obj != null and loc_obj.has_method(&"pseudo_transform"):
			display_lore = str(loc_obj.call(&"pseudo_transform", display_lore))

	var d_map := {"en": desc_en, "vi": desc_vi}
	var kind_desc: String = str(d_map.get(lang, "")).strip_edges()
	if kind_desc == "":
		kind_desc = desc_en if desc_en != "" else desc_vi

	return {
		"has_custom": has_custom_name or has_custom_lore,
		"has_custom_name": has_custom_name,
		"has_custom_lore": has_custom_lore,
		"name": display_name,
		"name_en": c_en if c_en != "" else kind_en,
		"name_vi": c_vi if c_vi != "" else kind_vi,
		"custom_name_en": c_en,
		"custom_name_vi": c_vi,
		"lore": display_lore,
		"lore_en": l_en,
		"lore_vi": l_vi,
		"kind_desc": kind_desc,
		"kind_name_en": kind_en,
		"kind_name_vi": kind_vi,
	}


## Pure-peek list of Great Project records & eligible unbuilt sites inside [param province_id]
## (accepts either integer province id e.g. `83` or `"v83"` record id). Ordered by ascending
## numeric `continent_id`, fallback lexicographical `place_id`; returns `[]` for non-eligible
## provinces. Enforces `UX B2` Option A (`can_pledge = false`, `can_start_work = false` when
## `holder_kind == "player"`). Deep-copied, zero `WorldDB` or `rng` writes.
static func province_great_projects(s: Object, province_id: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s == null or s.gd == null or s.db == null:
		return out
	var vid: String = (
		Provinces.rid(int(province_id)) if (province_id is int or province_id is float) else str(province_id)
	)
	if vid.is_valid_int():
		vid = Provinces.rid(vid.to_int())
	var prov: Dictionary = s.db.peek_record(Provinces.TABLE, vid) if vid != "" else {}
	if prov.is_empty():
		return out

	var place_ids: Array[String] = []
	var seen: Dictionary = {}
	var candidates_raw: Array = [prov.get("seat_place", "")]
	if prov.get("places", null) is Array:
		candidates_raw.append_array(prov["places"] as Array)
	for rec_v in GreatProjects.province_records(s.db, vid):
		if rec_v is Dictionary:
			candidates_raw.append((rec_v as Dictionary).get("place_id", (rec_v as Dictionary).get("id", "")))
	for raw_pid in candidates_raw:
		var pid: String = str(raw_pid)
		if pid != "" and not seen.has(pid):
			seen[pid] = true
			place_ids.append(pid)

	var projected: Array[Dictionary] = []
	for pid in place_ids:
		var place: Dictionary = s.db.peek_record("places", pid)
		if place.is_empty():
			continue
		var existing: Dictionary = GreatProjects.place_record(s.db, pid)
		if not existing.is_empty():
			projected.append(_gp_project_record(s, place, prov, existing, true))
		elif (
			not bool(place.get("hidden", false))
			and not GreatProjects.eligible_kinds(s.gd, s.db, place, prov).is_empty()
		):
			var synth: Dictionary = GreatProjects.make_record(pid, int(place.get("continent_id", -1)), vid, "", 0)
			projected.append(_gp_project_record(s, place, prov, synth, true))

	projected.sort_custom(GreatProjects._compare_records)
	for item in projected:
		out.append(item.duplicate(true))
	return out


## Pure-peek Formula F5 active Signature Landmark Perk access evaluation at [param place_id]
## (`province-panel.md`, `UX R6`). Covers all 7 F5 access statuses, cadence, structured
## `fee_breakdown` & `perk_breakdown` (`Breakdown.to_dict()`), pass toggle state, and auto-pause
## detection. Deep-copied, zero `WorldDB` or `rng` writes.
static func great_project_access(s: Object, place_id: String) -> Dictionary:
	var empty_bd: Dictionary = Breakdown.new("").to_dict()
	var base_empty := {
		"has_active_perk": false,
		"place_id": place_id,
		"kind": "",
		"perk_name": "",
		"perk_desc": "",
		"perk_cadence": "",
		"standing_state": GreatProjects.STANDING_UNBUILT,
		"perk_active": false,
		"access_status": "",
		"access_status_key": "",
		"access_tier": "none",
		"access_fee": 0,
		"holder_id": "",
		"holder_kind": "unheld",
		"holder_name": "",
		"holder_openness": 0,
		"player_st": 0.0,
		"is_patron": false,
		"fee_breakdown": empty_bd,
		"perk_breakdown": empty_bd,
		"pass_enabled": false,
		"auto_paused": false,
		"auto_pause_reason": "",
		"can_toggle": false,
		"toggle_refusal_reason": "",
	}
	if s == null or s.gd == null or s.db == null or place_id == "":
		return base_empty.duplicate(true)
	var place: Dictionary = s.db.peek_record("places", place_id)
	var rec: Dictionary = GreatProjects.place_record(s.db, place_id)
	if place.is_empty() or rec.is_empty():
		return base_empty.duplicate(true)

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var kind: String = str(rec.get("kind", ""))
	var kd: Dictionary = GreatProjects.kind_def(gd, kind)
	var has_active: bool = str(kd.get("access_class", "passive")) != "passive"
	var cadence: String = str(kd.get("access_cadence", ""))
	var ss: String = str(rec.get("standing_state", GreatProjects.STANDING_UNBUILT))
	var perk_active: bool = GreatProjects.is_perk_active(gd, rec)
	var chk: Dictionary = GreatProjects.access_check(gd, db, c, place)
	var holder_id: String = str(chk.get("holder_id", ""))
	var hkind: String = str(chk.get("holder_kind", GreatProjects.holder_kind(holder_id)))
	var fee: int = int(chk.get("fee", 0))
	var tier: String = str(chk.get("access_tier", "none"))
	var chk_ok: bool = bool(chk.get("ok", false))
	var chk_reason: String = str(chk.get("reason", ""))

	var access_status: String = ""
	if perk_active:
		match tier:
			"member", "own_ground":
				access_status = "free_member"
			"patron":
				access_status = "free_patron"
			"unheld", "passive":
				access_status = "free_unheld"
			"honored":
				access_status = "free_honored"
			"outsider":
				access_status = "outsider_fee"
			_:
				if chk_reason == "hostile_or_war":
					access_status = "refused_hostile"
				elif chk_reason == "sect_closed" or chk_reason == "not_owner":
					access_status = "refused_closed"
	elif chk_reason == "hostile_or_war":
		access_status = "refused_hostile"
	elif chk_reason == "sect_closed":
		access_status = "refused_closed"

	var pass_enabled: bool = c != null and c.gp_access_toggles.has(place_id)
	var look_locked: bool = str(s.pending_blocker().get("kind", "none")) != "none"
	var present: bool = c != null and GreatProjects.player_present_for_access(c, place_id, kind)
	var is_continuous: bool = cadence in ["per_season", "yearly_array", "seasonal"]
	var short_lt: bool = fee > 0 and c != null and c.linh_thach < fee

	var auto_paused: bool = false
	var auto_pause_reason: String = ""
	if pass_enabled and is_continuous:
		var ap_code: String = (
			"away" if not present else (chk_reason if not chk_ok else ("insufficient_stones" if short_lt else ""))
		)
		if ap_code != "":
			auto_paused = true
			auto_pause_reason = GreatProjects.refusal_loc_key(ap_code)

	var can_toggle: bool = false
	var toggle_refusal: String = ""
	if has_active and is_continuous:
		if look_locked:
			toggle_refusal = GreatProjects.refusal_loc_key("look_only_lock")
		elif pass_enabled:
			can_toggle = true
		elif not perk_active:
			toggle_refusal = GreatProjects.refusal_loc_key(
				"monument_unpaid" if ss == GreatProjects.STANDING_UNPAID else "monument_incomplete"
			)
		elif not chk_ok:
			toggle_refusal = GreatProjects.refusal_loc_key(chk_reason)
		elif not present:
			toggle_refusal = GreatProjects.refusal_loc_key("away")
		elif short_lt:
			toggle_refusal = GreatProjects.refusal_loc_key("insufficient_stones")
		else:
			can_toggle = true

	return (
		{
			"has_active_perk": has_active,
			"place_id": place_id,
			"kind": kind,
			"perk_name": ("gp.kind.%s.perk_name" % kind) if kind != "" else "",
			"perk_desc": ("gp.kind.%s.perk_desc" % kind) if kind != "" else "",
			"perk_cadence": cadence,
			"standing_state": ss,
			"perk_active": perk_active,
			"access_status": access_status,
			"access_status_key": ("gp.access." + access_status) if access_status != "" else "",
			"access_tier": tier,
			"access_fee": fee,
			"holder_id": holder_id,
			"holder_kind": hkind,
			"holder_name": _gp_holder_name(db, holder_id, hkind),
			"holder_openness": int(chk.get("open_dial", 0)),
			"player_st": float(chk.get("standing", 0.0)),
			"is_patron":
			c != null and hkind != "player" and bool(Dictionary(rec.get("patron_ids", {})).get(c.id, false)),
			"fee_breakdown": GreatProjects.fee_breakdown_for(gd, c, kind, chk),
			"perk_breakdown": GreatProjects.perk_breakdown_for(gd, kind, rec, not perk_active),
			"pass_enabled": pass_enabled,
			"auto_paused": auto_paused,
			"auto_pause_reason": auto_pause_reason,
			"can_toggle": can_toggle,
			"toggle_refusal_reason": toggle_refusal,
		}
		. duplicate(true)
	)


static func _abode_gp_empty(
	ok: bool, err: String, look_locked: bool, min_grade: int, min_density: float, tho_cut: float
) -> Dictionary:
	return {
		"ok": ok,
		"error": err,
		"has_home": false,
		"home_kind": "",
		"here": false,
		"away_locked": false,
		"look_only_locked": look_locked,
		"unlocked": false,
		"lock_reason_key": "",
		"is_founded_sect_seat": false,
		"abode_grade": 0,
		"active_density": 0.0,
		"req":
		{
			"grade": 0,
			"grade_min": min_grade,
			"density": 0.0,
			"density_min": min_density,
			"grade_ok": false,
			"density_ok": false,
			"raise_grade_enabled": false,
			"raise_grade_reason_key": ""
		},
		"grade_drop_parity_active": false,
		"free_lvl": 0,
		"free_lvl_source": "abode_grade",
		"province_project_busy": false,
		"busy_place_name": "",
		"tho_cut": tho_cut,
		"candidate_kinds": [],
		"record": null,
		"tu_linh_upkeep_cut": null,
	}


## Pure-peek Phase-2 Own-Ground Monument view for `AbodeScreen` (`abode-screen.md`, `UX R6`).
## Shares `_gp_project_record()` identically with [method province_great_projects] so `record`
## matches the canonical 33+-key DTO 1-to-1 while enabling own-ground controls when at home.
## Deep-copied, zero `WorldDB` or `rng` writes.
static func abode_great_project(s: Object) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return _abode_gp_empty(false, "no_session", false, 4, 1.5, 0.0)
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var consts: Dictionary = GreatProjects.constants(gd)
	var min_grade: int = int(consts.get("abode_min_grade", 4))
	var min_density: float = float(consts.get("abode_min_density", 1.5))
	var look_locked: bool = str(s.pending_blocker().get("kind", "none")) != "none"
	var tho_cut: float = GreatProjects.tho_upkeep_cut(gd, c.linh_can.purity("tho") if c.linh_can != null else 0.0)

	var home: Dictionary = db.peek_record("places", c.home_id) if c.home_id != "" else {}
	var qi: Dictionary = Dictionary(home.get("qi", {})) if not home.is_empty() else {}
	var ab_rec: Dictionary = CaveAbode.home_rec(qi, c.id) if not qi.is_empty() else {}
	if home.is_empty() or ab_rec.is_empty():
		return _abode_gp_empty(true, "", look_locked, min_grade, min_density, tho_cut)

	var is_ab: bool = CaveAbode.is_abode(ab_rec)
	var home_kind: String = (
		"abode" if is_ab else ("starting_room" if bool(ab_rec.get("origin", false)) else "residence")
	)
	var here: bool = c.location_id == c.home_id
	var prov_id: String = str(home.get("province_id", ""))
	var prov: Dictionary = db.peek_record(Provinces.TABLE, prov_id) if prov_id != "" else {}
	var elig_own: Dictionary = GreatProjects.check_own_ground_eligibility(gd, db, c, home, s.sheet())
	var unlocked: bool = bool(elig_own.get("ok", false))
	var is_sect_seat: bool = bool(elig_own.get("is_sect_seat", false))
	var g: int = CaveAbode.grade_of(ab_rec) if is_ab else int(elig_own.get("grade", 0))
	var active_density: float = float(elig_own.get("density", 0.0))

	var raise_enabled: bool = false
	var raise_reason_key: String = ""
	if home_kind != "abode":
		raise_reason_key = "ui.abode.monument.locked_residence"
	elif look_locked:
		raise_reason_key = GreatProjects.refusal_loc_key("look_only_lock")
	elif not here:
		raise_reason_key = GreatProjects.refusal_loc_key("away")
	elif g >= 5:
		raise_reason_key = ""
	elif int(ab_rec.get("pending", 0)) > 0:
		raise_reason_key = GreatProjects.refusal_loc_key("project_already_active")
	elif (g + 1) > CaveAbode.top_grade(gd, c.realm_index):
		raise_reason_key = GreatProjects.refusal_loc_key("grade_or_density_low")
	else:
		raise_enabled = true

	var lock_reason_key: String = (
		""
		if unlocked
		else (
			"ui.abode.monument.locked_residence"
			if (home_kind != "abode" and not is_sect_seat)
			else GreatProjects.refusal_loc_key("abode_requirements_not_met")
		)
	)
	var existing: Dictionary = GreatProjects.place_record(db, c.home_id)
	var free_lvl: int = (
		GreatProjects.free_level_from_institutions(
			GreatProjects.institutions_level(gd, db, db.peek_record("sects", c.sect_id))
		)
		if is_sect_seat
		else (maxi(1, g) + int(consts.get("abode_free_level_offset", 2)))
	)
	var busy: bool = prov_id != "" and GreatProjects.has_active_work_in_province(db, prov_id, c.home_id)
	var busy_place_name: String = ""
	if busy:
		for prec_v in GreatProjects.province_records(db, prov_id):
			if prec_v is Dictionary:
				var prec: Dictionary = prec_v as Dictionary
				var ppid: String = str(prec.get("place_id", prec.get("id", "")))
				if (
					ppid != c.home_id
					and str(prec.get("work_phase", GreatProjects.PHASE_IDLE)) != GreatProjects.PHASE_IDLE
				):
					busy_place_name = str(db.peek_record("places", ppid).get("name", ppid))
					break

	return (
		{
			"ok": true,
			"error": "",
			"has_home": true,
			"home_kind": home_kind,
			"here": here,
			"away_locked": not here,
			"look_only_locked": look_locked,
			"unlocked": unlocked,
			"lock_reason_key": lock_reason_key,
			"is_founded_sect_seat": is_sect_seat,
			"abode_grade": g,
			"active_density": active_density,
			"req":
			{
				"grade": g,
				"grade_min": min_grade,
				"density": active_density,
				"density_min": min_density,
				"grade_ok": g >= min_grade,
				"density_ok": active_density + 1e-9 >= min_density,
				"raise_grade_enabled": raise_enabled,
				"raise_grade_reason_key": raise_reason_key,
			},
			"grade_drop_parity_active":
			(
				home_kind == "abode"
				and not is_sect_seat
				and not unlocked
				and not existing.is_empty()
				and int(existing.get("stage", 0)) >= 1
			),
			"free_lvl": free_lvl,
			"free_lvl_source": "sect_institutions" if is_sect_seat else "abode_grade",
			"province_project_busy": busy,
			"busy_place_name": busy_place_name,
			"tho_cut": tho_cut,
			"candidate_kinds": _gp_candidate_kinds_for(s, home, prov, not is_sect_seat, free_lvl),
			"record": _gp_project_record(s, home, prov, existing, false) if not existing.is_empty() else null,
			"tu_linh_upkeep_cut": gp_tu_linh_upkeep_cut(s, c.home_id),
		}
		. duplicate(true)
	)


## Pure-peek sparse continent-wide Great Project overlay list for `MapView` / `MapScreen` / `PlacesPanel`
## (`hud.md` Elements `36–37`, `UX R3`, `ADR-0006`, `ADR-0014`). Iterates strictly over `db.table("great_projects")`
## (never scanning all 1,494 places) and filters by `MapKnowledge.knows_place`. Deep-copied, zero writes.
static func map_great_projects(s: Object) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s == null or s.gd == null or s.db == null or s.db.count(GreatProjects.TABLE) == 0:
		return out
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var know: MapKnowledge = s.knowledge
	for rec_v in GreatProjects.sorted_records(db):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var pid: String = str(rec.get("place_id", rec.get("id", "")))
		if pid == "":
			continue
		var place: Dictionary = db.peek_record("places", pid)
		if place.is_empty() or bool(place.get("hidden", false)) or (know != null and not know.knows_place(pid)):
			continue
		var kind: String = str(rec.get("kind", ""))
		var wid: Dictionary = resolve_wonder_identity(gd, rec)
		var prov_id: String = str(rec.get("province_id", place.get("province_id", "")))
		var prov: Dictionary = db.peek_record(Provinces.TABLE, prov_id) if prov_id != "" else {}
		var holder_id: String = GreatProjects.gp_holder(db, place, prov, rec)
		var hkind: String = GreatProjects.holder_kind(holder_id)
		var sp_info: Dictionary = GreatProjects.stage_sprite_info(rec, place)
		var sp_key: String = str(sp_info.get("stage_sprite_key", ""))
		var has_art: bool = bool(sp_info.get("has_custom_stage_art", false))
		var far_emblem: bool = GreatProjects.is_complete_active(gd, rec)
		var wp_m: String = str(rec.get("work_phase", GreatProjects.PHASE_IDLE))
		var eta_m: Dictionary = _gp_funding_eta(gd, db, rec, holder_id, wp_m)
		var is_pinned_m: bool = _is_wonder_pinned(db, holder_id, hkind, pid, rec)
		(
			out
			. append(
				(
					{
						"place_id": pid,
						"continent_id": int(rec.get("continent_id", place.get("continent_id", -1))),
						"province_id": prov_id,
						"place_name": str(place.get("name", pid)),
						"kind": kind,
						"name": str(wid["name_en"]),
						"name_key": ("gp.kind.%s.name" % kind) if kind != "" else "",
						"name_han": str(wid["name_vi"]),
						"name_han_key": ("gp.kind.%s.name_han" % kind) if kind != "" else "",
						"custom_name_en": str(wid["custom_name_en"]),
						"custom_name_vi": str(wid["custom_name_vi"]),
						"has_custom_name": bool(wid["has_custom_name"]),
						"lore": str(wid["lore"]),
						"lore_en": str(wid["lore_en"]),
						"lore_vi": str(wid["lore_vi"]),
						"has_custom_lore": bool(wid["has_custom_lore"]),
						"stage": int(rec.get("stage", 0)),
						"max_stages": GreatProjects.stage_count(gd, kind),
						"refinement": int(rec.get("refinement", 0)),
						"effective_stage": GreatProjects.effective_stage(rec),
						"standing_state": str(rec.get("standing_state", GreatProjects.STANDING_UNBUILT)),
						"work_phase": wp_m,
						"work_mode": str(rec.get("work_mode", GreatProjects.MODE_NONE)),
						"seasons_left": int(rec.get("seasons_left", 0)),
						"funding_eta_seasons": int(eta_m.funding_eta_seasons),
						"projected_annual_investment": int(eta_m.projected_annual_investment),
						"is_pinned_priority": is_pinned_m,
						"unpaid_seasons": int(rec.get("unpaid_seasons", 0)),
						"holder_id": holder_id,
						"holder_kind": hkind,
						"holder_name": _gp_holder_name(db, holder_id, hkind),
						"is_patron":
						(
							c != null
							and hkind != "player"
							and bool(Dictionary(rec.get("patron_ids", {})).get(c.id, false))
						),
						"stage_sprite_key": sp_key,
						"sprite_file": sp_key,
						"has_custom_stage_art": has_art,
						"has_custom_sprite": has_art,
						"far_map_emblem_active": far_emblem,
						"show_far_emblem": far_emblem,
						"perk_name": ("gp.kind.%s.perk_name" % kind) if kind != "" else "",
						"perk_desc": ("gp.kind.%s.perk_desc" % kind) if kind != "" else "",
						"tile": Array(sp_info.get("tile", [])).duplicate(),
						"size_tiles": float(sp_info.get("size_tiles", 0.0)),
					}
					. duplicate(true)
				)
			)
		)
	return out


static func _gp_start_mode(
	mode: String, step: int, cost: int, seasons: int, bd: Dictionary, ok: bool, rk: String
) -> Dictionary:
	return {
		"work_mode": mode,
		"target_step": step,
		"target_cost": cost,
		"seasons": seasons,
		"cost_breakdown": bd,
		"ok": ok,
		"reason_key": rk
	}


## Shared canonical Great Project record projection helper (`UX R6`) feeding both
## [method province_great_projects] and [method abode_great_project].record with 100% key parity.
static func _gp_project_record(
	s: Object, place: Dictionary, prov: Dictionary, rec: Dictionary, for_province_window: bool
) -> Dictionary:
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var consts: Dictionary = GreatProjects.constants(gd)

	var pid: String = str(rec.get("place_id", place.get("id", "")))
	var cid: int = int(rec.get("continent_id", place.get("continent_id", -1)))
	var prov_id: String = str(rec.get("province_id", prov.get("id", place.get("province_id", ""))))
	var kind: String = str(rec.get("kind", ""))
	var kd: Dictionary = GreatProjects.kind_def(gd, kind) if kind != "" else {}
	var max_st: int = GreatProjects.stage_count(gd, kind) if kind != "" else 0

	var holder_id: String = GreatProjects.gp_holder(db, place, prov, rec)
	var hkind: String = GreatProjects.holder_kind(holder_id)
	var holder_label_key: String = (
		"ui.abode.monument.holder_own_ground"
		if hkind == "player"
		else ("ui.abode.monument.holder_sect_seat" if hkind == "sect" else "ui.province.gp.holder_unheld")
	)
	var prov_busy: bool = prov_id != "" and GreatProjects.has_active_work_in_province(db, prov_id, pid)

	var stage: int = int(rec.get("stage", 0))
	var refinement: int = int(rec.get("refinement", 0))
	var ss: String = str(rec.get("standing_state", GreatProjects.STANDING_UNBUILT))
	var damaged_s: int = int(rec.get("damaged_stage", 0))
	var wp: String = str(rec.get("work_phase", GreatProjects.PHASE_IDLE))

	var target_cost: int = int(rec.get("target_cost", 0))
	var pool_lt: int = int(rec.get("pool_lt", 0))
	var eta_info: Dictionary = _gp_funding_eta(gd, db, rec, holder_id, wp)
	var rem_lt: int = int(eta_info.rem_lt)
	var npc_alloc: int = int(eta_info.npc_alloc)
	var est_seas_left: int = int(eta_info.est_seasons_left)
	var funding_eta: int = int(eta_info.funding_eta_seasons)
	var proj_annual_inv: int = int(eta_info.projected_annual_investment)
	var is_pinned: bool = _is_wonder_pinned(db, holder_id, hkind, pid, rec)

	var pledged_total: int = int(Dictionary(rec.get("pledges_total", {})).get(c.id, 0)) if c != null else 0
	var pledged_stage: int = int(rec.get("player_pledged_stage", 0))
	var patron_lt_abs: int = int(consts.get("patron_lt_abs", 10000))
	var patron_frac: float = float(consts.get("patron_threshold_frac", 0.25))
	var is_patron: bool = (
		c != null and hkind != "player" and bool(Dictionary(rec.get("patron_ids", {})).get(c.id, false))
	)
	var patron_needed: int = 0
	if hkind == "sect" and not is_patron:
		var need_abs: int = maxi(0, patron_lt_abs - pledged_total)
		patron_needed = (
			mini(need_abs, maxi(0, int(ceil(patron_frac * float(target_cost) - 1e-9)) - pledged_stage))
			if target_cost > 0
			else need_abs
		)

	var base_min_p: int = int(consts.get("min_pledge", 100))
	var min_pledge: int = mini(rem_lt, base_min_p) if rem_lt > 0 else base_min_p
	var player_lt: int = c.linh_thach if c != null else 0
	var player_st: float = GreatProjects.player_standing(db, holder_id, c) if (hkind == "sect" and c != null) else 0.0
	var st_raw_used: int = (
		int(c.gp_st_raw_used.get(holder_id, 0))
		if (c != null and hkind == "sect" and c.gp_st_season == s.season_index())
		else 0
	)

	var look_locked: bool = str(s.pending_blocker().get("kind", "none")) != "none"
	var hostile_or_war: bool = false
	var is_elder_plus: bool = false
	if hkind == "sect" and c != null:
		var sect: Dictionary = db.peek_record("sects", holder_id)
		hostile_or_war = (
			(player_st <= float(consts.get("hostile_threshold", -30)))
			or GreatProjects.is_player_at_war_with(db, c, sect)
		)
		is_elder_plus = (
			(c.sect_id == holder_id)
			and (c.sect_rank in ["truong_lao", "tong_chu"] or str(sect.get("leader_id", "")) == c.id)
		)

	var is_owner_player: bool = c != null and hkind == "player" and holder_id == "player:" + c.id
	var at_place: bool = c != null and c.location_id == pid
	var hide_player_in_prov: bool = for_province_window and hkind == "player"

	var can_pledge: bool = false
	var pledge_refusal: String = ""
	if not hide_player_in_prov and wp == GreatProjects.PHASE_FUNDING and rem_lt > 0:
		var pc: String = (
			"look_only_lock"
			if look_locked
			else (
				"not_owner"
				if (hkind == "player" and not is_owner_player)
				else (
					"away"
					if (hkind == "player" and not at_place)
					else (
						"hostile_or_war"
						if hostile_or_war
						else ("insufficient_stones" if player_lt < min_pledge else "")
					)
				)
			)
		)
		if pc == "":
			can_pledge = true
		else:
			pledge_refusal = GreatProjects.refusal_loc_key(pc)

	var free_lvl: int = GreatProjects.free_level_for(gd, db, place, prov, rec)
	var is_pg: bool = hkind == "player"
	var candidates: Array[Dictionary] = []
	if ss == GreatProjects.STANDING_UNBUILT and wp == GreatProjects.PHASE_IDLE:
		candidates = _gp_candidate_kinds_for(s, place, prov, is_pg, free_lvl)

	var work_auth_ok: bool = false
	var work_auth_refusal: String = ""
	if not hide_player_in_prov:
		var wc: String = (
			"look_only_lock"
			if look_locked
			else (
				"province_project_busy"
				if prov_busy
				else (
					"project_already_active"
					if wp != GreatProjects.PHASE_IDLE
					else (
						("not_owner" if not is_owner_player else ("away" if not at_place else ""))
						if hkind == "player"
						else (
							("hostile_or_war" if hostile_or_war else ("not_authorized" if not is_elder_plus else ""))
							if hkind == "sect"
							else ""
						)
					)
				)
			)
		)
		if wc == "":
			work_auth_ok = true
		else:
			work_auth_refusal = GreatProjects.refusal_loc_key(wc)

	var start_modes: Array[Dictionary] = []
	if wp == GreatProjects.PHASE_IDLE:
		if ss == GreatProjects.STANDING_UNBUILT and not candidates.is_empty():
			var first_c: Dictionary = candidates[0]
			var own_ok: bool = true
			var own_rk: String = ""
			if (
				is_pg
				and c != null
				and not bool(GreatProjects.check_own_ground_eligibility(gd, db, c, place, s.sheet()).get("ok", false))
			):
				own_ok = false
				own_rk = GreatProjects.refusal_loc_key("abode_requirements_not_met")
			start_modes.append(
				_gp_start_mode(
					GreatProjects.MODE_STAGE,
					1,
					int(first_c.get("stage1_cost", 0)),
					int(first_c.get("stage1_seasons", 1)),
					Dictionary(first_c.get("cost_breakdown", {})).duplicate(true),
					work_auth_ok and own_ok,
					work_auth_refusal if not work_auth_ok else own_rk
				)
			)
		elif ss == GreatProjects.STANDING_DAMAGED and damaged_s >= 1 and kind != "":
			start_modes.append(
				_gp_start_mode(
					GreatProjects.MODE_REPAIR,
					damaged_s,
					GreatProjects.repair_cost(gd, kind, damaged_s, free_lvl),
					GreatProjects.repair_seasons(gd, kind, damaged_s),
					GreatProjects.repair_cost_breakdown(gd, kind, damaged_s, free_lvl),
					work_auth_ok,
					work_auth_refusal
				)
			)
		elif ss == GreatProjects.STANDING_INTACT and kind != "" and max_st > 0:
			var is_ref: bool = stage >= max_st
			var step_n: int = (refinement + 1) if is_ref else (stage + 1)
			var eff_n: int = (max_st + step_n) if is_ref else step_n
			start_modes.append(
				_gp_start_mode(
					GreatProjects.MODE_REFINEMENT if is_ref else GreatProjects.MODE_STAGE,
					step_n,
					GreatProjects.stage_cost(gd, kind, eff_n, free_lvl),
					GreatProjects.build_seasons(gd, kind, eff_n),
					GreatProjects.cost_breakdown(gd, kind, eff_n, free_lvl),
					work_auth_ok,
					work_auth_refusal
				)
			)

	var can_start_work: bool = false
	var start_work_refusal: String = "" if hide_player_in_prov else work_auth_refusal
	if not hide_player_in_prov and not start_modes.is_empty():
		can_start_work = bool(start_modes[0].get("ok", false))
		start_work_refusal = "" if can_start_work else str(start_modes[0].get("reason_key", work_auth_refusal))

	var tho_purity: float = c.linh_can.purity("tho") if (c != null and c.linh_can != null) else 0.0
	var up_season: int = 0
	var up_cash: int = 0
	var up_kind: int = 0
	if kind != "" and stage >= 1 and GreatProjects.is_upkept(gd, kind):
		if is_pg:
			up_season = GreatProjects.upkeep_player_ground(gd, kind, stage, refinement, tho_purity)
			up_cash = up_season
		else:
			up_season = GreatProjects.upkeep_season(gd, kind, stage, refinement)
			var spl: Dictionary = GreatProjects.split_cash_kind(up_season, 0.5)
			up_cash = int(spl.get("cash", 0))
			up_kind = int(spl.get("kind", 0))

	var perk_unlocked: bool = GreatProjects.is_perk_active(gd, rec)
	var perk_status: String = (
		"active"
		if perk_unlocked
		else (
			"paused_unpaid"
			if (ss == GreatProjects.STANDING_UNPAID and max_st > 0 and stage >= max_st)
			else (
				"paused_damaged"
				if (ss == GreatProjects.STANDING_DAMAGED and max_st > 0 and stage >= max_st)
				else "locked"
			)
		)
	)
	var sp_info: Dictionary = GreatProjects.stage_sprite_info(rec, place)
	var wid: Dictionary = resolve_wonder_identity(gd, rec) if kind != "" else {}

	return (
		{
			"place_id": pid,
			"continent_id": cid,
			"place_name": str(place.get("name", pid)),
			"place_name_key": ("place.%d" % cid) if cid >= 0 else "",
			"province_id": prov_id,
			"kind": kind,
			"name": str(wid.get("name_en", "")) if kind != "" else "",
			"name_key": ("gp.kind.%s.name" % kind) if kind != "" else "",
			"name_han": str(wid.get("name_vi", "")) if kind != "" else "",
			"name_han_key": ("gp.kind.%s.name_han" % kind) if kind != "" else "",
			"custom_name_en": str(wid.get("custom_name_en", "")) if kind != "" else "",
			"custom_name_vi": str(wid.get("custom_name_vi", "")) if kind != "" else "",
			"has_custom_name": bool(wid.get("has_custom_name", false)) if kind != "" else false,
			"lore": str(wid.get("lore", "")) if kind != "" else "",
			"lore_en": str(wid.get("lore_en", "")) if kind != "" else "",
			"lore_vi": str(wid.get("lore_vi", "")) if kind != "" else "",
			"has_custom_lore": bool(wid.get("has_custom_lore", false)) if kind != "" else false,
			"maintenance": str(kd.get("maintenance", "")) if kind != "" else "",
			"candidate_kinds": candidates,
			"holder_id": holder_id,
			"holder_kind": hkind,
			"holder_name": _gp_holder_name(db, holder_id, hkind),
			"holder_label_key": holder_label_key,
			"is_own_sect_holder": c != null and hkind == "sect" and c.sect_id == holder_id,
			"province_project_busy": prov_busy,
			"stage": stage,
			"max_stages": max_st,
			"refinement": refinement,
			"effective_stage": GreatProjects.effective_stage(rec),
			"standing_state": ss,
			"unpaid_seasons": int(rec.get("unpaid_seasons", 0)),
			"ruin_seasons": int(consts.get("ruin_seasons", 4)),
			"damaged_stage": damaged_s,
			"work_phase": wp,
			"work_mode": str(rec.get("work_mode", GreatProjects.MODE_NONE)),
			"seasons_left": int(rec.get("seasons_left", 0)),
			"work_paused_unpaid": ss == GreatProjects.STANDING_UNPAID and wp == GreatProjects.PHASE_BUILDING,
			"target_cost": target_cost,
			"pool_lt": pool_lt,
			"rem_lt": rem_lt,
			"npc_alloc": npc_alloc,
			"est_seasons_left": est_seas_left,
			"funding_eta_seasons": funding_eta,
			"projected_annual_investment": proj_annual_inv,
			"is_pinned_priority": is_pinned,
			"player_pledged_total": pledged_total,
			"player_pledged_stage": pledged_stage,
			"is_patron": is_patron,
			"patron_needed_lt": patron_needed,
			"patron_lt_abs": patron_lt_abs,
			"patron_threshold_frac": patron_frac,
			"min_pledge": min_pledge,
			"max_pledge": mini(rem_lt, player_lt) if rem_lt > 0 else 0,
			"player_linh_thach": player_lt,
			"player_st": player_st,
			"gp_cp_per_lt": float(consts.get("gp_cp_per_lt", 0.5)),
			"gp_st_lt_unit": int(consts.get("gp_st_lt_unit", 1000)),
			"gp_st_cap_season": int(consts.get("gp_st_cap_season", 10)),
			"gp_st_raw_used": st_raw_used,
			"look_only_locked": look_locked,
			"can_pledge": can_pledge,
			"pledge_refusal_reason": pledge_refusal,
			"can_start_work": can_start_work,
			"start_work_modes": start_modes,
			"next_work": start_modes[0] if not start_modes.is_empty() else null,
			"start_work_refusal_reason": start_work_refusal,
			"lever_breakdowns": GreatProjects.lever_breakdowns_for(gd, db, place, rec),
			"perk_unlocked": perk_unlocked,
			"perk_status": perk_status,
			"perk_name": ("gp.kind.%s.perk_name" % kind) if kind != "" else "",
			"perk_desc": ("gp.kind.%s.perk_desc" % kind) if kind != "" else "",
			"perk_access_class": "passive" if str(kd.get("access_class", "passive")) == "passive" else "active",
			"perk_breakdown": GreatProjects.perk_breakdown_for(gd, kind, rec, not perk_unlocked),
			"upkeep_season": up_season,
			"upkeep_cash": up_cash,
			"upkeep_kind": up_kind,
			"upkeep_breakdown": GreatProjects.upkeep_breakdown(gd, kind, stage, refinement, is_pg, tho_purity),
			"setback_breakdown": GreatProjects.setback_breakdown_for(gd, db, prov_id),
			"stage_sprite_key": str(sp_info.get("stage_sprite_key", "")),
			"has_custom_stage_art": bool(sp_info.get("has_custom_stage_art", false)),
			"far_map_emblem_active": GreatProjects.is_complete_active(gd, rec),
			"tile": Array(sp_info.get("tile", [])).duplicate(),
			"size_tiles": float(sp_info.get("size_tiles", 0.0)),
		}
		. duplicate(true)
	)


static func _gp_candidate_kinds_for(
	s: Object, place: Dictionary, prov: Dictionary, is_player_ground: bool, free_lvl: int
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s == null or s.gd == null or s.db == null or place.is_empty():
		return out
	var gd: GameData = s.gd
	var c: Character = s.player
	var tho_purity: float = c.linh_can.purity("tho") if (c != null and c.linh_can != null) else 0.0
	for k in GreatProjects.eligible_kinds(
		gd, s.db, place, prov, {"phase2_own_ground": true} if is_player_ground else {}
	):
		var kd: Dictionary = GreatProjects.kind_def(gd, k)
		var up1: int = (
			(
				GreatProjects.upkeep_player_ground(gd, k, 1, 0, tho_purity)
				if is_player_ground
				else GreatProjects.upkeep_season(gd, k, 1, 0)
			)
			if GreatProjects.is_upkept(gd, k)
			else 0
		)
		(
			out
			. append(
				{
					"kind": k,
					"name_key": "gp.kind.%s.name" % k,
					"name_han": str(kd.get("name_vi", "")),
					"name_han_key": "gp.kind.%s.name_han" % k,
					"max_stages": GreatProjects.stage_count(gd, k),
					"maintenance": str(kd.get("maintenance", "permanent")),
					"stage1_cost": GreatProjects.stage_cost(gd, k, 1, free_lvl),
					"stage1_seasons": GreatProjects.build_seasons(gd, k, 1),
					"cost_breakdown": GreatProjects.cost_breakdown(gd, k, 1, free_lvl),
					"stage1_upkeep": up1,
					"upkeep_breakdown": GreatProjects.upkeep_breakdown(gd, k, 1, 0, is_player_ground, tho_purity),
					"lever_summary_key": "gp.kind.%s.lever_summary" % k,
					"perk_name": "gp.kind.%s.perk_name" % k,
					"perk_desc": "gp.kind.%s.perk_desc" % k,
					"perk_breakdown": GreatProjects.perk_breakdown_for(gd, k, {}, true),
				}
			)
		)
	return out


## Pure-peek Tú Linh Abode upkeep reduction projection for [param home_id].
static func gp_tu_linh_upkeep_cut(s: Object, home_id: String) -> Variant:
	if s == null or s.gd == null or s.db == null or s.player == null or home_id == "":
		return null
	var rec: Dictionary = GreatProjects.place_record(s.db, home_id)
	if rec.is_empty() or str(rec.get("kind", "")) != "tu_linh_dai_tran" or not GreatProjects.is_perk_active(s.gd, rec):
		return null
	var acc: Dictionary = great_project_access(s, home_id)
	var mult_res: Dictionary = GreatProjects.layer1_array_upkeep_mult(s.gd, s.db, s.player, home_id)
	var r_eff: int = GreatProjects.effective_refinement(s.gd, rec)
	var pk: Dictionary = Dictionary(GreatProjects.kind_def(s.gd, "tu_linh_dai_tran").get("perk", {}))
	var preview_mult: float = GreatProjects.h_red(float(1 + r_eff), float(pk.get("layer1_array_upkeep_c", 0.20)))
	var active: bool = bool(mult_res.get("active", false))
	var bd_v: Variant = mult_res.get("breakdown", null)
	var bd_dict: Dictionary
	if bd_v is Breakdown:
		bd_dict = (bd_v as Breakdown).to_dict()
	else:
		var prev_bd := Breakdown.new("Tụ Linh Trận Yearly Upkeep")
		prev_bd.base("Base upkeep multiplier", 1.0)
		prev_bd.mul("Qi Spiral Convergence", preview_mult)
		bd_dict = prev_bd.to_dict()
	return (
		{
			"active": active,
			"multiplier": float(mult_res.get("mult", 1.0)) if active else preview_mult,
			"refinement": r_eff,
			"access_kind": str(_TU_LINH_ACCESS_MAP.get(str(acc.get("access_tier", "refused")), "refused")),
			"access_status": str(acc.get("access_status", "")),
			"access_fee": int(acc.get("access_fee", 0)),
			"toggle_eligible": bool(acc.get("can_toggle", false)) or bool(acc.get("pass_enabled", false)),
			"toggle_enabled": bool(acc.get("pass_enabled", false)),
			"auto_paused": bool(acc.get("auto_paused", false)),
			"auto_paused_reason_key": str(acc.get("auto_pause_reason", "")),
			"breakdown": bd_dict,
			"breakdown_steps": Array(bd_dict.get("steps", [])).duplicate(true),
		}
		. duplicate(true)
	)


static func _gp_holder_name(db: WorldDB, holder_id: String, hkind: String) -> String:
	if db == null or holder_id == "" or hkind == "unheld":
		return ""
	if hkind == "player":
		var pid: String = holder_id.substr(7) if holder_id.begins_with("player:") else holder_id
		return str(db.peek_record("people", pid).get("name", pid))
	return str(db.peek_record("sects", holder_id).get("name", holder_id))


## Pure read-only check whether [param pid] / [param rec] matches its holding sect's `pinned_wonder_id`
## (`T2-05`, `P2-4`, Council D5b, ADR-0006).
static func _is_wonder_pinned(db: WorldDB, holder_id: String, hkind: String, pid: String, rec: Dictionary) -> bool:
	if db == null or hkind != "sect" or holder_id == "":
		return false
	var sect: Dictionary = db.peek_record("sects", holder_id)
	if sect.is_empty():
		return false
	var pinned_id: String = str(sect.get("pinned_wonder_id", "")).strip_edges()
	if pinned_id == "":
		return false
	return pid == pinned_id or str(rec.get("id", "")) == pinned_id


## Pure read-only Funding ETA projection from current pool and projected sect investment (`T2-05`, `P2-4`).
## Returns `{rem_lt, npc_alloc, projected_annual_investment, est_seasons_left, funding_eta_seasons}`.
## - When `work_phase == PHASE_BUILDING` (or `PHASE_FUNDING` with `rem_lt == 0`), `funding_eta_seasons == 0`.
## - When `work_phase == PHASE_FUNDING` with `rem_lt > 0` and `npc_alloc > 0`, `funding_eta_seasons == ceil(rem_lt / npc_alloc)`.
## - Otherwise (idle, player-ground awaiting pledges, broke/contested sect), `funding_eta_seasons == -1`.
static func _gp_funding_eta(
	gd: GameData, db: WorldDB, rec: Dictionary, holder_id: String, work_phase: String
) -> Dictionary:
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4))) if gd != null else 4
	var target_cost: int = int(rec.get("target_cost", 0))
	var pool_lt: int = int(rec.get("pool_lt", 0))
	var rem_lt: int = maxi(0, target_cost - pool_lt) if work_phase == GreatProjects.PHASE_FUNDING else 0
	var npc_alloc: int = GreatProjects.estimate_npc_allocation(gd, db, rec, holder_id)
	var est_seas: int = int(ceil(float(rem_lt) / float(npc_alloc))) if (npc_alloc > 0 and rem_lt > 0) else -1
	var funding_eta: int = -1
	if work_phase == GreatProjects.PHASE_BUILDING:
		funding_eta = 0
	elif work_phase == GreatProjects.PHASE_FUNDING:
		funding_eta = 0 if rem_lt <= 0 else est_seas
	return {
		"rem_lt": rem_lt,
		"npc_alloc": npc_alloc,
		"projected_annual_investment": npc_alloc * spy,
		"est_seasons_left": est_seas,
		"funding_eta_seasons": funding_eta,
	}


## Pure-peek continent-wide Great Wonders Ledger (`Council P1-8`, `T2-05`, `P2-4`, ADR-0006, ADR-0014):
## sparsely iterates `db.table("great_projects")` via [method GreatProjects.sorted_records],
## surfacing built and in-progress Wonders with identity, stage/refinement/work telemetry,
## funding ETA, pinned sovereign priority, patron status, live F5 perk access, and travel ETA.
## Zero mutation to WorldDB, Character, or RNG.
static func great_wonders_ledger(s: Object, loc: Variant = null) -> Dictionary:
	if s == null or s.gd == null or s.db == null:
		return {
			"ok": false,
			"total": 0,
			"completed_count": 0,
			"active_work_count": 0,
			"patron_count": 0,
			"pinned_wonder_id": "",
			"wonders": [],
		}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var know: MapKnowledge = s.knowledge
	var sh: StatSheet = s.sheet() if c != null else null
	var f_spd: float = Travel.speed_factor(gd, sh.total("travel_speed_pct") if sh != null else 0.0)
	var tg: TravelGrid = TravelGrid.of(gd)
	var here_p: Dictionary = (
		db.peek_record("places", c.location_id) if (c != null and c.location_id != "") else {}
	)
	var player_pinned_id: String = ""
	if c != null and c.sect_id != "":
		player_pinned_id = str(db.peek_record("sects", c.sect_id).get("pinned_wonder_id", "")).strip_edges()
	var wonders: Array[Dictionary] = []
	var comp_n: int = 0
	var work_n: int = 0
	var pat_n: int = 0

	for rec_v in GreatProjects.sorted_records(db):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var pid: String = str(rec.get("place_id", rec.get("id", "")))
		var kind: String = str(rec.get("kind", ""))
		if pid == "" or kind == "":
			continue
		var place: Dictionary = db.peek_record("places", pid)
		if place.is_empty():
			continue
		var known: bool = know == null or know.knows_place(pid)
		if bool(place.get("hidden", false)) and not known:
			continue
		var prov_id: String = str(rec.get("province_id", place.get("province_id", "")))
		var prov: Dictionary = db.peek_record(Provinces.TABLE, prov_id) if prov_id != "" else {}
		var reg_id: String = str(place.get("region_id", prov.get("region_id", "")))
		var reg: Dictionary = db.peek_record("regions", reg_id) if reg_id != "" else {}
		var holder_id: String = GreatProjects.gp_holder(db, place, prov, rec)
		var hkind: String = GreatProjects.holder_kind(holder_id)
		var wid: Dictionary = resolve_wonder_identity(gd, rec, loc)
		var stage: int = int(rec.get("stage", 0))
		var max_st: int = GreatProjects.stage_count(gd, kind)
		var refinement: int = int(rec.get("refinement", 0))
		var wp: String = str(rec.get("work_phase", GreatProjects.PHASE_IDLE))
		var is_comp: bool = GreatProjects.is_complete_active(gd, rec)
		var is_work: bool = wp != GreatProjects.PHASE_IDLE
		var is_pat: bool = (
			c != null and hkind != "player" and bool(Dictionary(rec.get("patron_ids", {})).get(c.id, false))
		)
		if is_comp:
			comp_n += 1
		if is_work:
			work_n += 1
		if is_pat:
			pat_n += 1
		var target_cost: int = int(rec.get("target_cost", 0))
		var pool_lt: int = int(rec.get("pool_lt", 0))
		var eta_info: Dictionary = _gp_funding_eta(gd, db, rec, holder_id, wp)
		var is_pinned: bool = _is_wonder_pinned(db, holder_id, hkind, pid, rec)
		var progress_pct: float = (
			100.0
			if (not is_work and max_st > 0 and stage >= max_st)
			else (
				clampf(float(pool_lt) / float(maxi(1, target_cost)) * 100.0, 0.0, 100.0)
				if (wp == GreatProjects.PHASE_FUNDING and target_cost > 0)
				else (float(stage) / float(maxi(1, max_st)) * 100.0 if max_st > 0 else 0.0)
			)
		)
		var acc: Dictionary = great_project_access(s, pid)
		var travel_s: float = -1.0
		if c != null and pid == c.location_id:
			travel_s = 0.0
		elif c != null and not here_p.is_empty():
			if tg.errors.is_empty() and here_p.has("tile") and place.has("tile"):
				var trip: Dictionary = tg.trip(
					Vector2i(int(here_p.tile[0]), int(here_p.tile[1])),
					Vector2i(int(place.tile[0]), int(place.tile[1])),
					"ground",
					f_spd
				)
				if not trip.is_empty():
					travel_s = float(trip.seasons)
			if travel_s < 0.0:
				var route: Dictionary = Travel.quickest(db, c.location_id, pid, f_spd)
				if not route.is_empty():
					travel_s = float(route.seasons)
		wonders.append(
			{
				"place_id": pid,
				"continent_id": int(rec.get("continent_id", place.get("continent_id", -1))),
				"place_name": str(place.get("name", pid)),
				"province_id": prov_id,
				"region_id": reg_id,
				"region_name": str(reg.get("name", reg_id)),
				"kind": kind,
				"name": str(wid.get("name", kind)),
				"name_en": str(wid.get("name_en", kind)),
				"name_vi": str(wid.get("name_vi", "")),
				"has_custom_name": bool(wid.get("has_custom_name", false)),
				"lore": str(wid.get("lore", "")),
				"stage": stage,
				"max_stages": max_st,
				"refinement": refinement,
				"effective_stage": GreatProjects.effective_stage(rec),
				"standing_state": str(rec.get("standing_state", GreatProjects.STANDING_UNBUILT)),
				"work_phase": wp,
				"work_mode": str(rec.get("work_mode", GreatProjects.MODE_NONE)),
				"seasons_left": int(rec.get("seasons_left", 0)),
				"pool_lt": pool_lt,
				"target_cost": target_cost,
				"rem_lt": int(eta_info.rem_lt),
				"npc_alloc": int(eta_info.npc_alloc),
				"projected_annual_investment": int(eta_info.projected_annual_investment),
				"funding_eta_seasons": int(eta_info.funding_eta_seasons),
				"is_pinned_priority": is_pinned,
				"progress_pct": snappedf(progress_pct, 0.1),
				"holder_id": holder_id,
				"holder_kind": hkind,
				"holder_name": _gp_holder_name(db, holder_id, hkind),
				"is_patron": is_pat,
				"player_pledged_total": int(Dictionary(rec.get("pledges_total", {})).get(c.id, 0)) if c != null else 0,
				"perk_active": bool(acc.get("perk_active", false)),
				"perk_name": str(acc.get("perk_name", "")),
				"perk_desc": str(acc.get("perk_desc", "")),
				"access_status": str(acc.get("access_status", "")),
				"access_tier": str(acc.get("access_tier", "none")),
				"access_fee": int(acc.get("access_fee", 0)),
				"known_place": known,
				"is_here": c != null and pid == c.location_id,
				"travel_seasons": snappedf(travel_s, 0.01) if travel_s >= 0.0 else -1.0,
			}
		)
	return (
		{
			"ok": true,
			"total": wonders.size(),
			"completed_count": comp_n,
			"active_work_count": work_n,
			"patron_count": pat_n,
			"pinned_wonder_id": player_pinned_id,
			"wonders": wonders,
		}
		. duplicate(true)
	)
