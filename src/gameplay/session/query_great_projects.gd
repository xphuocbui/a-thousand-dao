extends RefCounted
## Read-only Great Projects (#49) projections (ADR-0006, ADR-0013).
##
## Extracted read-only collaborator behind [GameQuery]. Holds zero `static var` mutable caches
## (ADR-0006, AC-GL-30) and zero back-references to [GameQuery] or [GameSession].

const _QCommon := preload("res://src/gameplay/session/query_common.gd")


## Pure-peek list of Great Project records & eligible unbuilt sites inside [param province_id]
## (accepts either integer province id e.g. `83` or `"v83"` record id). Ordered by ascending
## numeric `continent_id`, fallback lexicographical `place_id`; returns `[]` for non-eligible
## provinces. Enforces `UX B2` Option A (`can_pledge = false`, `can_start_work = false` when
## `holder_kind == "player"`). Deep-copied, zero `WorldDB` or `rng` writes.
static func province_great_projects(s: Object, province_id: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s == null or s.gd == null or s.db == null:
		return out
	var vid: String = Provinces.rid(int(province_id)) if (province_id is int or province_id is float) else str(province_id)
	if vid.is_valid_int():
		vid = Provinces.rid(vid.to_int())
	if vid == "":
		return out
	var prov: Dictionary = s.db.peek_record(Provinces.TABLE, vid)
	if prov.is_empty():
		return out

	var place_ids: Array[String] = []
	var seen: Dictionary = {}
	var seat_pid: String = str(prov.get("seat_place", ""))
	if seat_pid != "":
		seen[seat_pid] = true
		place_ids.append(seat_pid)
	var plist_v: Variant = prov.get("places", null)
	if plist_v is Array:
		for raw_pid in plist_v as Array:
			var pid: String = str(raw_pid)
			if pid != "" and not seen.has(pid):
				seen[pid] = true
				place_ids.append(pid)
	for rec_v in GreatProjects.province_records(s.db, vid):
		if rec_v is Dictionary:
			var rpid: String = str((rec_v as Dictionary).get("place_id", (rec_v as Dictionary).get("id", "")))
			if rpid != "" and not seen.has(rpid):
				seen[rpid] = true
				place_ids.append(rpid)

	var projected: Array[Dictionary] = []
	for pid in place_ids:
		var place: Dictionary = s.db.peek_record("places", pid)
		if place.is_empty():
			continue
		var existing: Dictionary = GreatProjects.place_record(s.db, pid)
		if not existing.is_empty():
			projected.append(_gp_project_record(s, place, prov, existing, true))
		elif not bool(place.get("hidden", false)):
			var elig: Array[String] = GreatProjects.eligible_kinds(s.gd, s.db, place, prov)
			if not elig.is_empty():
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
	var access_class: String = str(kd.get("access_class", "passive"))
	var has_active: bool = access_class != "passive"
	var cadence: String = str(kd.get("access_cadence", ""))
	var ss: String = str(rec.get("standing_state", GreatProjects.STANDING_UNBUILT))
	var perk_active: bool = GreatProjects.is_perk_active(gd, rec)
	var chk: Dictionary = GreatProjects.access_check(gd, db, c, place)
	var holder_id: String = str(chk.get("holder_id", ""))
	var hkind: String = str(chk.get("holder_kind", GreatProjects.holder_kind(holder_id)))
	var holder_name: String = _gp_holder_name(db, holder_id, hkind)
	var o_dial: int = int(chk.get("open_dial", 0))
	var player_st: float = float(chk.get("standing", 0.0))
	var fee: int = int(chk.get("fee", 0))
	var tier: String = str(chk.get("access_tier", "none"))
	var chk_ok: bool = bool(chk.get("ok", false))
	var chk_reason: String = str(chk.get("reason", ""))
	var is_patron: bool = c != null and hkind != "player" and bool(Dictionary(rec.get("patron_ids", {})).get(c.id, false))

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
	else:
		if chk_reason == "hostile_or_war":
			access_status = "refused_hostile"
		elif chk_reason == "sect_closed":
			access_status = "refused_closed"

	var pass_enabled: bool = c != null and c.gp_access_toggles.has(place_id)
	var look_locked: bool = str(s.pending_blocker().get("kind", "none")) != "none"
	var present: bool = c != null and GreatProjects.player_present_for_access(c, place_id, kind)
	var is_continuous: bool = cadence in ["per_season", "yearly_array", "seasonal"]

	var auto_paused: bool = false
	var auto_pause_reason: String = ""
	if pass_enabled and is_continuous:
		if not present:
			auto_paused = true
			auto_pause_reason = GreatProjects.refusal_loc_key("away")
		elif not chk_ok:
			auto_paused = true
			auto_pause_reason = GreatProjects.refusal_loc_key(chk_reason)
		elif fee > 0 and c != null and c.linh_thach < fee:
			auto_paused = true
			auto_pause_reason = GreatProjects.refusal_loc_key("insufficient_stones")

	var can_toggle: bool = false
	var toggle_refusal: String = ""
	if has_active and is_continuous:
		if look_locked:
			toggle_refusal = GreatProjects.refusal_loc_key("look_only_lock")
		elif pass_enabled:
			can_toggle = true
		elif not perk_active:
			toggle_refusal = GreatProjects.refusal_loc_key("monument_unpaid" if ss == GreatProjects.STANDING_UNPAID else "monument_incomplete")
		elif not chk_ok:
			toggle_refusal = GreatProjects.refusal_loc_key(chk_reason)
		elif not present:
			toggle_refusal = GreatProjects.refusal_loc_key("away")
		elif fee > 0 and c != null and c.linh_thach < fee:
			toggle_refusal = GreatProjects.refusal_loc_key("insufficient_stones")
		else:
			can_toggle = true

	var out := {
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
		"holder_name": holder_name,
		"holder_openness": o_dial,
		"player_st": player_st,
		"is_patron": is_patron,
		"fee_breakdown": GreatProjects.fee_breakdown_for(gd, c, kind, chk),
		"perk_breakdown": GreatProjects.perk_breakdown_for(gd, kind, rec, not perk_active),
		"pass_enabled": pass_enabled,
		"auto_paused": auto_paused,
		"auto_pause_reason": auto_pause_reason,
		"can_toggle": can_toggle,
		"toggle_refusal_reason": toggle_refusal,
	}
	return out.duplicate(true)


## Pure-peek Phase-2 Own-Ground Monument view for `AbodeScreen` (`abode-screen.md`, `UX R6`).
## Shares `_gp_project_record()` identically with [method province_great_projects] so `record`
## matches the canonical 33+-key DTO 1-to-1 while enabling own-ground controls when at home.
## Deep-copied, zero `WorldDB` or `rng` writes.
static func abode_great_project(s: Object) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {
			"ok": false,
			"error": "no_session",
			"has_home": false,
			"home_kind": "",
			"here": false,
			"away_locked": false,
			"look_only_locked": false,
			"unlocked": false,
			"lock_reason_key": "",
			"is_founded_sect_seat": false,
			"abode_grade": 0,
			"active_density": 0.0,
			"req": {"grade": 0, "grade_min": 4, "density": 0.0, "density_min": 1.5, "grade_ok": false, "density_ok": false, "raise_grade_enabled": false, "raise_grade_reason_key": ""},
			"grade_drop_parity_active": false,
			"free_lvl": 0,
			"free_lvl_source": "abode_grade",
			"province_project_busy": false,
			"busy_place_name": "",
			"tho_cut": 0.0,
			"candidate_kinds": [],
			"record": null,
			"tu_linh_upkeep_cut": null,
		}

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var consts: Dictionary = GreatProjects.constants(gd)
	var min_grade: int = int(consts.get("abode_min_grade", 4))
	var min_density: float = float(consts.get("abode_min_density", 1.5))
	var look_locked: bool = str(s.pending_blocker().get("kind", "none")) != "none"
	var tho_purity: float = c.linh_can.purity("tho") if c.linh_can != null else 0.0
	var tho_cut: float = GreatProjects.tho_upkeep_cut(gd, tho_purity)

	var home: Dictionary = db.peek_record("places", c.home_id) if c.home_id != "" else {}
	var qi: Dictionary = Dictionary(home.get("qi", {})) if not home.is_empty() else {}
	var ab_rec: Dictionary = CaveAbode.home_rec(qi, c.id) if not qi.is_empty() else {}
	var has_home: bool = not home.is_empty() and not ab_rec.is_empty()
	if not has_home:
		return {
			"ok": true,
			"error": "",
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
			"req": {"grade": 0, "grade_min": min_grade, "density": 0.0, "density_min": min_density, "grade_ok": false, "density_ok": false, "raise_grade_enabled": false, "raise_grade_reason_key": ""},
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

	var is_ab: bool = CaveAbode.is_abode(ab_rec)
	var home_kind: String = "abode" if is_ab else ("starting_room" if bool(ab_rec.get("origin", false)) else "residence")
	var here: bool = c.location_id == c.home_id
	var prov_id: String = str(home.get("province_id", ""))
	var prov: Dictionary = db.peek_record(Provinces.TABLE, prov_id) if prov_id != "" else {}
	var sh: StatSheet = s.sheet()
	var elig_own: Dictionary = GreatProjects.check_own_ground_eligibility(gd, db, c, home, sh)
	var unlocked: bool = bool(elig_own.get("ok", false))
	var is_sect_seat: bool = bool(elig_own.get("is_sect_seat", false))
	var g: int = CaveAbode.grade_of(ab_rec) if is_ab else int(elig_own.get("grade", 0))
	var active_density: float = float(elig_own.get("density", 0.0))
	var grade_ok: bool = g >= min_grade
	var density_ok: bool = active_density + 1e-9 >= min_density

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

	var lock_reason_key: String = ""
	if not unlocked:
		lock_reason_key = "ui.abode.monument.locked_residence" if (home_kind != "abode" and not is_sect_seat) else GreatProjects.refusal_loc_key("abode_requirements_not_met")

	var existing: Dictionary = GreatProjects.place_record(db, c.home_id)
	var has_standing: bool = not existing.is_empty() and int(existing.get("stage", 0)) >= 1
	var grade_drop_parity: bool = (home_kind == "abode") and not is_sect_seat and not unlocked and has_standing

	var free_lvl_source: String = "sect_institutions" if is_sect_seat else "abode_grade"
	var free_lvl: int = 0
	if is_sect_seat:
		var sect: Dictionary = db.peek_record("sects", c.sect_id)
		free_lvl = GreatProjects.free_level_from_institutions(GreatProjects.institutions_level(gd, db, sect))
	else:
		free_lvl = maxi(1, g) + int(consts.get("abode_free_level_offset", 2))

	var busy: bool = prov_id != "" and GreatProjects.has_active_work_in_province(db, prov_id, c.home_id)
	var busy_place_name: String = ""
	if busy:
		for prec_v in GreatProjects.province_records(db, prov_id):
			if prec_v is Dictionary:
				var prec: Dictionary = prec_v as Dictionary
				var ppid: String = str(prec.get("place_id", prec.get("id", "")))
				if ppid != c.home_id and str(prec.get("work_phase", GreatProjects.PHASE_IDLE)) != GreatProjects.PHASE_IDLE:
					busy_place_name = str(db.peek_record("places", ppid).get("name", ppid))
					break

	var is_player_ground: bool = not is_sect_seat
	var candidates: Array[Dictionary] = _gp_candidate_kinds_for(s, home, prov, is_player_ground, free_lvl)
	var rec_view: Variant = null
	if not existing.is_empty():
		rec_view = _gp_project_record(s, home, prov, existing, false)

	var out := {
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
		"req": {
			"grade": g,
			"grade_min": min_grade,
			"density": active_density,
			"density_min": min_density,
			"grade_ok": grade_ok,
			"density_ok": density_ok,
			"raise_grade_enabled": raise_enabled,
			"raise_grade_reason_key": raise_reason_key,
		},
		"grade_drop_parity_active": grade_drop_parity,
		"free_lvl": free_lvl,
		"free_lvl_source": free_lvl_source,
		"province_project_busy": busy,
		"busy_place_name": busy_place_name,
		"tho_cut": tho_cut,
		"candidate_kinds": candidates,
		"record": rec_view,
		"tu_linh_upkeep_cut": gp_tu_linh_upkeep_cut(s, c.home_id),
	}
	return out.duplicate(true)


## Pure-peek sparse continent-wide Great Project overlay list for `MapView` / `MapScreen` / `PlacesPanel`
## (`hud.md` Elements `36–37`, `UX R3`, `ADR-0006`, `ADR-0014`). Iterates strictly over `db.table("great_projects")`
## (never scanning all 1,494 places) and filters by `MapKnowledge.knows_place`. Deep-copied, zero writes.
static func map_great_projects(s: Object) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s == null or s.gd == null or s.db == null:
		return out
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	if db.count(GreatProjects.TABLE) == 0:
		return out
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
		if place.is_empty() or bool(place.get("hidden", false)):
			continue
		if know != null and not know.knows_place(pid):
			continue
		var kind: String = str(rec.get("kind", ""))
		var kd: Dictionary = GreatProjects.kind_def(gd, kind)
		var prov_id: String = str(rec.get("province_id", place.get("province_id", "")))
		var prov: Dictionary = db.peek_record(Provinces.TABLE, prov_id) if prov_id != "" else {}
		var holder_id: String = GreatProjects.gp_holder(db, place, prov, rec)
		var hkind: String = GreatProjects.holder_kind(holder_id)
		var holder_name: String = _gp_holder_name(db, holder_id, hkind)
		var is_patron: bool = c != null and hkind != "player" and bool(Dictionary(rec.get("patron_ids", {})).get(c.id, false))
		var sp_info: Dictionary = GreatProjects.stage_sprite_info(rec, place)
		var sp_key: String = str(sp_info.get("stage_sprite_key", ""))
		var has_art: bool = bool(sp_info.get("has_custom_stage_art", false))
		var far_emblem: bool = GreatProjects.is_complete_active(gd, rec)
		var row := {
			"place_id": pid,
			"continent_id": int(rec.get("continent_id", place.get("continent_id", -1))),
			"province_id": prov_id,
			"place_name": str(place.get("name", pid)),
			"kind": kind,
			"name": str(kd.get("name_en", kind)),
			"name_key": ("gp.kind.%s.name" % kind) if kind != "" else "",
			"name_han": str(kd.get("name_vi", "")),
			"name_han_key": ("gp.kind.%s.name_han" % kind) if kind != "" else "",
			"stage": int(rec.get("stage", 0)),
			"max_stages": GreatProjects.stage_count(gd, kind),
			"refinement": int(rec.get("refinement", 0)),
			"effective_stage": GreatProjects.effective_stage(rec),
			"standing_state": str(rec.get("standing_state", GreatProjects.STANDING_UNBUILT)),
			"work_phase": str(rec.get("work_phase", GreatProjects.PHASE_IDLE)),
			"work_mode": str(rec.get("work_mode", GreatProjects.MODE_NONE)),
			"seasons_left": int(rec.get("seasons_left", 0)),
			"unpaid_seasons": int(rec.get("unpaid_seasons", 0)),
			"holder_id": holder_id,
			"holder_kind": hkind,
			"holder_name": holder_name,
			"is_patron": is_patron,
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
		out.append(row.duplicate(true))
	return out


## Shared canonical Great Project record projection helper (`UX R6`) feeding both
## [method province_great_projects] and [method abode_great_project].record with 100% key parity.
static func _gp_project_record(
		s: Object,
		place: Dictionary,
		prov: Dictionary,
		rec: Dictionary,
		for_province_window: bool) -> Dictionary:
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
	var maint: String = str(kd.get("maintenance", "")) if kind != "" else ""

	var holder_id: String = GreatProjects.gp_holder(db, place, prov, rec)
	var hkind: String = GreatProjects.holder_kind(holder_id)
	var holder_name: String = _gp_holder_name(db, holder_id, hkind)
	var holder_label_key: String = "ui.province.gp.holder_unheld"
	if hkind == "player":
		holder_label_key = "ui.abode.monument.holder_own_ground"
	elif hkind == "sect":
		holder_label_key = "ui.abode.monument.holder_sect_seat"
	var is_own_sect: bool = c != null and hkind == "sect" and c.sect_id == holder_id
	var prov_busy: bool = prov_id != "" and GreatProjects.has_active_work_in_province(db, prov_id, pid)

	var stage: int = int(rec.get("stage", 0))
	var refinement: int = int(rec.get("refinement", 0))
	var eff_stage: int = GreatProjects.effective_stage(rec)
	var ss: String = str(rec.get("standing_state", GreatProjects.STANDING_UNBUILT))
	var unpaid_s: int = int(rec.get("unpaid_seasons", 0))
	var ruin_s: int = int(consts.get("ruin_seasons", 4))
	var damaged_s: int = int(rec.get("damaged_stage", 0))
	var wp: String = str(rec.get("work_phase", GreatProjects.PHASE_IDLE))
	var wm: String = str(rec.get("work_mode", GreatProjects.MODE_NONE))
	var seas_left: int = int(rec.get("seasons_left", 0))
	var work_paused_unpaid: bool = (ss == GreatProjects.STANDING_UNPAID and wp == GreatProjects.PHASE_BUILDING)

	var target_cost: int = int(rec.get("target_cost", 0))
	var pool_lt: int = int(rec.get("pool_lt", 0))
	var rem_lt: int = maxi(0, target_cost - pool_lt) if wp == GreatProjects.PHASE_FUNDING else 0
	var npc_alloc: int = GreatProjects.estimate_npc_allocation(gd, db, rec, holder_id)
	var est_seas_left: int = int(ceil(float(rem_lt) / float(npc_alloc))) if (npc_alloc > 0 and rem_lt > 0) else -1

	var pledges_map: Dictionary = Dictionary(rec.get("pledges_total", {}))
	var pledged_total: int = int(pledges_map.get(c.id, 0)) if c != null else 0
	var pledged_stage: int = int(rec.get("player_pledged_stage", 0))
	var patron_lt_abs: int = int(consts.get("patron_lt_abs", 10000))
	var patron_frac: float = float(consts.get("patron_threshold_frac", 0.25))
	var is_patron: bool = c != null and hkind != "player" and bool(Dictionary(rec.get("patron_ids", {})).get(c.id, false))
	var patron_needed: int = 0
	if hkind == "sect" and not is_patron:
		var need_abs: int = maxi(0, patron_lt_abs - pledged_total)
		if target_cost > 0:
			var stage_thr: int = int(ceil(patron_frac * float(target_cost) - 1e-9))
			var need_stage: int = maxi(0, stage_thr - pledged_stage)
			patron_needed = mini(need_abs, need_stage)
		else:
			patron_needed = need_abs

	var base_min_p: int = int(consts.get("min_pledge", 100))
	var min_pledge: int = mini(rem_lt, base_min_p) if rem_lt > 0 else base_min_p
	var player_lt: int = c.linh_thach if c != null else 0
	var max_pledge: int = mini(rem_lt, player_lt) if rem_lt > 0 else 0
	var player_st: float = GreatProjects.player_standing(db, holder_id, c) if (hkind == "sect" and c != null) else 0.0
	var cp_per_lt: float = float(consts.get("gp_cp_per_lt", 0.5))
	var st_lt_unit: int = int(consts.get("gp_st_lt_unit", 1000))
	var st_cap_season: int = int(consts.get("gp_st_cap_season", 10))
	var st_raw_used: int = 0
	if c != null and hkind == "sect" and c.gp_st_season == s.season_index():
		st_raw_used = int(c.gp_st_raw_used.get(holder_id, 0))

	var look_locked: bool = str(s.pending_blocker().get("kind", "none")) != "none"
	var hostile_or_war: bool = false
	var is_elder_plus: bool = false
	if hkind == "sect" and c != null:
		var sect: Dictionary = db.peek_record("sects", holder_id)
		var hostile_thr: float = float(consts.get("hostile_threshold", -30))
		hostile_or_war = (player_st <= hostile_thr) or GreatProjects.is_player_at_war_with(db, c, sect)
		is_elder_plus = (c.sect_id == holder_id) and (c.sect_rank in ["truong_lao", "tong_chu"] or str(sect.get("leader_id", "")) == c.id)

	var is_owner_player: bool = c != null and hkind == "player" and holder_id == "player:" + c.id
	var at_place: bool = c != null and c.location_id == pid

	var can_pledge: bool = false
	var pledge_refusal: String = ""
	if for_province_window and hkind == "player":
		can_pledge = false
		pledge_refusal = ""
	elif wp == GreatProjects.PHASE_FUNDING and rem_lt > 0:
		if look_locked:
			pledge_refusal = GreatProjects.refusal_loc_key("look_only_lock")
		elif hkind == "player" and not is_owner_player:
			pledge_refusal = GreatProjects.refusal_loc_key("not_owner")
		elif hkind == "player" and not at_place:
			pledge_refusal = GreatProjects.refusal_loc_key("away")
		elif hostile_or_war:
			pledge_refusal = GreatProjects.refusal_loc_key("hostile_or_war")
		elif player_lt < min_pledge:
			pledge_refusal = GreatProjects.refusal_loc_key("insufficient_stones")
		else:
			can_pledge = true

	var free_lvl: int = GreatProjects.free_level_for(gd, db, place, prov, rec)
	var is_pg: bool = (hkind == "player")
	var candidates: Array[Dictionary] = []
	if ss == GreatProjects.STANDING_UNBUILT and wp == GreatProjects.PHASE_IDLE:
		candidates = _gp_candidate_kinds_for(s, place, prov, is_pg, free_lvl)

	var work_auth_ok: bool = false
	var work_auth_refusal: String = ""
	if for_province_window and hkind == "player":
		work_auth_ok = false
		work_auth_refusal = ""
	elif look_locked:
		work_auth_refusal = GreatProjects.refusal_loc_key("look_only_lock")
	elif prov_busy:
		work_auth_refusal = GreatProjects.refusal_loc_key("province_project_busy")
	elif wp != GreatProjects.PHASE_IDLE:
		work_auth_refusal = GreatProjects.refusal_loc_key("project_already_active")
	elif hkind == "player":
		if not is_owner_player:
			work_auth_refusal = GreatProjects.refusal_loc_key("not_owner")
		elif not at_place:
			work_auth_refusal = GreatProjects.refusal_loc_key("away")
		else:
			work_auth_ok = true
	elif hkind == "sect":
		if hostile_or_war:
			work_auth_refusal = GreatProjects.refusal_loc_key("hostile_or_war")
		elif not is_elder_plus:
			work_auth_refusal = GreatProjects.refusal_loc_key("not_authorized")
		else:
			work_auth_ok = true
	else:
		# Unheld site (e.g., wild Sanctuary)
		work_auth_ok = true

	var start_modes: Array[Dictionary] = []
	if wp == GreatProjects.PHASE_IDLE:
		if ss == GreatProjects.STANDING_UNBUILT:
			if not candidates.is_empty():
				var first_c: Dictionary = candidates[0]
				var own_elig_ok: bool = true
				var own_elig_rk: String = ""
				if is_pg and c != null:
					var oe: Dictionary = GreatProjects.check_own_ground_eligibility(gd, db, c, place, s.sheet())
					if not bool(oe.get("ok", false)):
						own_elig_ok = false
						own_elig_rk = GreatProjects.refusal_loc_key("abode_requirements_not_met")
				start_modes.append({
					"work_mode": GreatProjects.MODE_STAGE,
					"target_step": 1,
					"target_cost": int(first_c.get("stage1_cost", 0)),
					"seasons": int(first_c.get("stage1_seasons", 1)),
					"cost_breakdown": Dictionary(first_c.get("cost_breakdown", {})).duplicate(true),
					"ok": work_auth_ok and own_elig_ok,
					"reason_key": work_auth_refusal if not work_auth_ok else own_elig_rk,
				})
		elif ss == GreatProjects.STANDING_DAMAGED and damaged_s >= 1 and kind != "":
			start_modes.append({
				"work_mode": GreatProjects.MODE_REPAIR,
				"target_step": damaged_s,
				"target_cost": GreatProjects.repair_cost(gd, kind, damaged_s, free_lvl),
				"seasons": GreatProjects.repair_seasons(gd, kind, damaged_s),
				"cost_breakdown": GreatProjects.repair_cost_breakdown(gd, kind, damaged_s, free_lvl),
				"ok": work_auth_ok,
				"reason_key": work_auth_refusal,
			})
		elif ss == GreatProjects.STANDING_INTACT and kind != "" and max_st > 0:
			if stage < max_st:
				var next_s: int = stage + 1
				start_modes.append({
					"work_mode": GreatProjects.MODE_STAGE,
					"target_step": next_s,
					"target_cost": GreatProjects.stage_cost(gd, kind, next_s, free_lvl),
					"seasons": GreatProjects.build_seasons(gd, kind, next_s),
					"cost_breakdown": GreatProjects.cost_breakdown(gd, kind, next_s, free_lvl),
					"ok": work_auth_ok,
					"reason_key": work_auth_refusal,
				})
			else:
				var next_r: int = refinement + 1
				var e_next: int = max_st + next_r
				start_modes.append({
					"work_mode": GreatProjects.MODE_REFINEMENT,
					"target_step": next_r,
					"target_cost": GreatProjects.stage_cost(gd, kind, e_next, free_lvl),
					"seasons": GreatProjects.build_seasons(gd, kind, e_next),
					"cost_breakdown": GreatProjects.cost_breakdown(gd, kind, e_next, free_lvl),
					"ok": work_auth_ok,
					"reason_key": work_auth_refusal,
				})

	var can_start_work: bool = false
	var start_work_refusal: String = work_auth_refusal
	if for_province_window and hkind == "player":
		can_start_work = false
		start_work_refusal = ""
	elif not start_modes.is_empty():
		can_start_work = bool((start_modes[0] as Dictionary).get("ok", false))
		start_work_refusal = "" if can_start_work else str((start_modes[0] as Dictionary).get("reason_key", work_auth_refusal))

	var tho_purity: float = c.linh_can.purity("tho") if (c != null and c.linh_can != null) else 0.0
	var up_season: int = 0
	var up_cash: int = 0
	var up_kind: int = 0
	if kind != "" and stage >= 1 and GreatProjects.is_upkept(gd, kind):
		if is_pg:
			up_season = GreatProjects.upkeep_player_ground(gd, kind, stage, refinement, tho_purity)
			up_cash = up_season
			up_kind = 0
		else:
			up_season = GreatProjects.upkeep_season(gd, kind, stage, refinement)
			var spl: Dictionary = GreatProjects.split_cash_kind(up_season, 0.5)
			up_cash = int(spl.get("cash", 0))
			up_kind = int(spl.get("kind", 0))

	var perk_unlocked: bool = GreatProjects.is_perk_active(gd, rec)
	var perk_status: String = "locked"
	if perk_unlocked:
		perk_status = "active"
	elif ss == GreatProjects.STANDING_UNPAID and max_st > 0 and stage >= max_st:
		perk_status = "paused_unpaid"
	elif ss == GreatProjects.STANDING_DAMAGED and max_st > 0 and stage >= max_st:
		perk_status = "paused_damaged"

	var sp_info: Dictionary = GreatProjects.stage_sprite_info(rec, place)
	var sp_key: String = str(sp_info.get("stage_sprite_key", ""))
	var has_art: bool = bool(sp_info.get("has_custom_stage_art", false))
	var far_emblem: bool = GreatProjects.is_complete_active(gd, rec)

	var dto := {
		"place_id": pid,
		"continent_id": cid,
		"place_name": str(place.get("name", pid)),
		"place_name_key": ("place.%d" % cid) if cid >= 0 else "",
		"province_id": prov_id,
		"kind": kind,
		"name": str(kd.get("name_en", kind)) if kind != "" else "",
		"name_key": ("gp.kind.%s.name" % kind) if kind != "" else "",
		"name_han": str(kd.get("name_vi", "")) if kind != "" else "",
		"name_han_key": ("gp.kind.%s.name_han" % kind) if kind != "" else "",
		"maintenance": maint,
		"candidate_kinds": candidates,
		"holder_id": holder_id,
		"holder_kind": hkind,
		"holder_name": holder_name,
		"holder_label_key": holder_label_key,
		"is_own_sect_holder": is_own_sect,
		"province_project_busy": prov_busy,
		"stage": stage,
		"max_stages": max_st,
		"refinement": refinement,
		"effective_stage": eff_stage,
		"standing_state": ss,
		"unpaid_seasons": unpaid_s,
		"ruin_seasons": ruin_s,
		"damaged_stage": damaged_s,
		"work_phase": wp,
		"work_mode": wm,
		"seasons_left": seas_left,
		"work_paused_unpaid": work_paused_unpaid,
		"target_cost": target_cost,
		"pool_lt": pool_lt,
		"rem_lt": rem_lt,
		"npc_alloc": npc_alloc,
		"est_seasons_left": est_seas_left,
		"player_pledged_total": pledged_total,
		"player_pledged_stage": pledged_stage,
		"is_patron": is_patron,
		"patron_needed_lt": patron_needed,
		"patron_lt_abs": patron_lt_abs,
		"patron_threshold_frac": patron_frac,
		"min_pledge": min_pledge,
		"max_pledge": max_pledge,
		"player_linh_thach": player_lt,
		"player_st": player_st,
		"gp_cp_per_lt": cp_per_lt,
		"gp_st_lt_unit": st_lt_unit,
		"gp_st_cap_season": st_cap_season,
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
		"stage_sprite_key": sp_key,
		"has_custom_stage_art": has_art,
		"far_map_emblem_active": far_emblem,
		"tile": Array(sp_info.get("tile", [])).duplicate(),
		"size_tiles": float(sp_info.get("size_tiles", 0.0)),
	}
	return dto.duplicate(true)


static func _gp_candidate_kinds_for(
		s: Object,
		place: Dictionary,
		prov: Dictionary,
		is_player_ground: bool,
		free_lvl: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s == null or s.gd == null or s.db == null or place.is_empty():
		return out
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var tho_purity: float = c.linh_can.purity("tho") if (c != null and c.linh_can != null) else 0.0
	var opts: Dictionary = {"phase2_own_ground": true} if is_player_ground else {}
	var elig: Array[String] = GreatProjects.eligible_kinds(gd, db, place, prov, opts)
	for k in elig:
		var kd: Dictionary = GreatProjects.kind_def(gd, k)
		var up1: int = 0
		if GreatProjects.is_upkept(gd, k):
			up1 = GreatProjects.upkeep_player_ground(gd, k, 1, 0, tho_purity) if is_player_ground else GreatProjects.upkeep_season(gd, k, 1, 0)
		out.append({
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
		})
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

	var tier: String = str(acc.get("access_tier", "refused"))
	var access_kind: String = "refused"
	match tier:
		"own_ground":
			access_kind = "own_ground"
		"member":
			access_kind = "member"
		"patron":
			access_kind = "patron"
		"honored", "unheld":
			access_kind = "honored"
		"outsider":
			access_kind = "outsider_pass"
		_:
			access_kind = "refused"

	var cut := {
		"active": active,
		"multiplier": float(mult_res.get("mult", 1.0)) if active else preview_mult,
		"refinement": r_eff,
		"access_kind": access_kind,
		"access_status": str(acc.get("access_status", "")),
		"access_fee": int(acc.get("access_fee", 0)),
		"toggle_eligible": bool(acc.get("can_toggle", false)) or bool(acc.get("pass_enabled", false)),
		"toggle_enabled": bool(acc.get("pass_enabled", false)),
		"auto_paused": bool(acc.get("auto_paused", false)),
		"auto_paused_reason_key": str(acc.get("auto_pause_reason", "")),
		"breakdown": bd_dict,
		"breakdown_steps": Array(bd_dict.get("steps", [])).duplicate(true),
	}
	return cut.duplicate(true)


static func _gp_holder_name(db: WorldDB, holder_id: String, hkind: String) -> String:
	if db == null or holder_id == "" or hkind == "unheld":
		return ""
	if hkind == "player":
		var pid: String = holder_id.substr(7) if holder_id.begins_with("player:") else holder_id
		return str(db.peek_record("people", pid).get("name", pid))
	return str(db.peek_record("sects", holder_id).get("name", holder_id))
