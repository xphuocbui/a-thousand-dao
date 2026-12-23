extends RefCounted
## Pure cap-lookup, preview-warning, and unified deterministic eviction helper for God Mode
## Dao-lineage creation (`design/gdd/dynamic-ages-and-lineages.md` Rule 10, ADR-0017 Addendum).
##
## Keeps `god_mode_ops.gd` strictly within its line-count baseline. When `dao_lineages.size() >= cap`
## (reading `dao_lineage_cap` from `GameData.dynamic_ages()` instead of hardcoding `128`):
## - Priority 1: lowest-renown unprotected extinct lineage (`living_members == 0` across both
##   `member_ids` and live `people.dao_lineage_id` / `su_mon_lineage_id`, non-player, non-watched,
##   not `blessed`, `renown_points < 100.0`).
## - Priority 2 (fallback when 0 extinct unprotected exist): lowest-renown unprotected active lineage
##   (`renown_points < 100.0`, non-player, non-watched, not `blessed`, fewest living members).
## - Returns `""` (`dao_lineage_cap_exceeded`) ONLY when all `cap` lineages are protected
##   (`renown_points >= 100.0`, player's lineage, watched lineage, or `blessed`).

const _PROTECTED_RENOWN_POINTS: float = 100.0


## Reads the configured continental Dao lineage cap from [param s]'s `GameData.dynamic_ages()`.
static func configured_cap(s: GameSession) -> int:
	if s != null and s.gd != null:
		var da: Dictionary = s.gd.dynamic_ages()
		if da.has("dao_lineage_cap"):
			return maxi(1, int(da["dao_lineage_cap"]))
	return DaoLineages.MAX_LINEAGES


static func _collect_watched_pids(db: WorldDB) -> Dictionary:
	var out: Dictionary = {}
	if db == null:
		return out
	var obs_v: Variant = db.peek_record("world", "w_observer_state")
	if obs_v is Dictionary:
		var wl_v: Variant = (obs_v as Dictionary).get("watchlist_npcs", null)
		if wl_v is Array:
			for raw_e in wl_v as Array:
				var eid: String = ""
				if raw_e is Dictionary:
					var ed: Dictionary = raw_e as Dictionary
					eid = str(ed.get("pid", ed.get("person_id", ed.get("id", "")))).strip_edges()
				else:
					eid = str(raw_e).strip_edges()
				if eid != "":
					out[eid] = true
		elif wl_v is Dictionary:
			for wk in wl_v as Dictionary:
				var eid: String = str(wk).strip_edges()
				if eid != "":
					out[eid] = true
	return out


## Purely selects the single best unprotected lineage ID to evict from [param lineages]
## without mutating [param db]. Checks both `member_ids` and live `people.dao_lineage_id` /
## `su_mon_lineage_id` holders across Priority 1 (extinct) and Priority 2 (active unprotected).
static func pick_evictable_id(db: WorldDB, lineages: Dictionary) -> String:
	if db == null or lineages.is_empty():
		return ""
	var people_tbl: Dictionary = db.table_view("people")
	var player_id: String = db.player_id()
	var has_pl: bool = player_id != ""
	var watched_pids: Dictionary = _collect_watched_pids(db)
	var living_by_lid: Dictionary = {}
	var player_lids: Dictionary = {}
	var watched_lids: Dictionary = {}
	for raw_p in db.living_raw():
		if typeof(raw_p) != TYPE_DICTIONARY:
			continue
		var pd: Dictionary = raw_p as Dictionary
		if pd.get("alive") != true:
			continue
		var pid: String = str(pd.get("id", "")).strip_edges()
		var is_pl: bool = has_pl and (pid == player_id or pd.get("is_player") == true)
		var is_wat: bool = bool(pd.get("observer_watched", false)) or (pid != "" and watched_pids.has(pid))
		for fk in ["dao_lineage_id", "su_mon_lineage_id"]:
			var lid_r: String = str(pd.get(fk, "")).strip_edges()
			if lid_r == "":
				continue
			var lset_v: Variant = living_by_lid.get(lid_r, null)
			if not (lset_v is Dictionary):
				lset_v = {}
				living_by_lid[lid_r] = lset_v
			(lset_v as Dictionary)[pid] = true
			if is_pl:
				player_lids[lid_r] = true
			if is_wat:
				watched_lids[lid_r] = true

	var best_ext_id: String = ""
	var best_ext_tier: int = 999
	var best_ext_pts: float = 1e18
	var best_ext_yr: int = 999999999

	var best_act_id: String = ""
	var best_act_tier: int = 999
	var best_act_pts: float = 1e18
	var best_act_liv: int = 999999999
	var best_act_yr: int = 999999999

	for raw_lid in lineages:
		var lid: String = raw_lid as String if raw_lid is String else str(raw_lid)
		var lv: Variant = lineages[raw_lid]
		if typeof(lv) != TYPE_DICTIONARY:
			return lid
		var ld: Dictionary = lv as Dictionary
		if bool(ld.get("blessed", false)):
			continue
		if player_lids.has(lid) or watched_lids.has(lid):
			continue
		var pts: float = float(ld.get("renown_points", ld.get("legacy", 0.0)))
		if pts >= _PROTECTED_RENOWN_POINTS:
			continue
		var lset: Dictionary = living_by_lid.get(lid, {}) as Dictionary if living_by_lid.has(lid) else {}
		var living_n: int = lset.size()
		var protected: bool = false
		if has_pl and str(ld.get("founder_id", "")).strip_edges() == player_id:
			protected = true
		var m_arr_v: Variant = ld.get("member_ids", null)
		if not protected and typeof(m_arr_v) == TYPE_ARRAY:
			for raw_m in m_arr_v as Array:
				var m_id: String = str(raw_m).strip_edges()
				if has_pl and m_id == player_id:
					protected = true
					break
				if m_id != "" and watched_pids.has(m_id):
					protected = true
					break
				var mp_v: Variant = people_tbl.get(raw_m, null)
				if typeof(mp_v) == TYPE_DICTIONARY:
					var mp: Dictionary = mp_v as Dictionary
					if bool(mp.get("observer_watched", false)) and mp.get("alive") == true:
						protected = true
						break
					if mp.get("alive") == true:
						if has_pl and mp.get("is_player") == true:
							protected = true
							break
						if not lset.has(m_id):
							living_n += 1
		if protected:
			continue
		var r_tier: int = int(ld.get("renown", 0))
		var yr: int = int(ld.get("founded_year", 0))
		if living_n == 0:
			if (
				best_ext_id == ""
				or r_tier < best_ext_tier
				or (r_tier == best_ext_tier and not is_equal_approx(pts, best_ext_pts) and pts < best_ext_pts)
				or (r_tier == best_ext_tier and is_equal_approx(pts, best_ext_pts) and yr < best_ext_yr)
				or (r_tier == best_ext_tier and is_equal_approx(pts, best_ext_pts) and yr == best_ext_yr and lid < best_ext_id)
			):
				best_ext_id = lid
				best_ext_tier = r_tier
				best_ext_pts = pts
				best_ext_yr = yr
		else:
			if (
				best_act_id == ""
				or r_tier < best_act_tier
				or (r_tier == best_act_tier and not is_equal_approx(pts, best_act_pts) and pts < best_act_pts)
				or (r_tier == best_act_tier and is_equal_approx(pts, best_act_pts) and living_n < best_act_liv)
				or (r_tier == best_act_tier and is_equal_approx(pts, best_act_pts) and living_n == best_act_liv and yr < best_act_yr)
				or (r_tier == best_act_tier and is_equal_approx(pts, best_act_pts) and living_n == best_act_liv and yr == best_act_yr and lid < best_act_id)
			):
				best_act_id = lid
				best_act_tier = r_tier
				best_act_pts = pts
				best_act_liv = living_n
				best_act_yr = yr

	return best_ext_id if best_ext_id != "" else best_act_id


## Pure preview helper returning `{ok, evicted_lineage_id, warnings}` (or `{ok: false, reason, message, ...}`
## when all `cap` lineages are protected and cannot be evicted).
static func preview_cap_eviction(s: GameSession, lineages: Dictionary) -> Dictionary:
	var cap_l: int = configured_cap(s)
	if lineages.size() < cap_l:
		return {"ok": true, "evicted_lineage_id": "", "warnings": []}
	var ev_id: String = pick_evictable_id(s.db, lineages)
	if ev_id == "":
		return {
			"ok": false,
			"reason": "dao_lineage_cap_exceeded",
			"message": "Maximum Dao lineages reached (%d/%d); all existing lineages are protected." % [lineages.size(), cap_l],
			"current_count": lineages.size(),
			"max_lineages": cap_l,
		}
	var ev_v: Variant = lineages.get(ev_id, null)
	var ev_name: String = str((ev_v as Dictionary).get("name", ev_id)) if ev_v is Dictionary else ev_id
	return {
		"ok": true,
		"evicted_lineage_id": ev_id,
		"warnings": [
			"Lineage cap reached (%d/%d): founding this lineage will retire minor lineage '%s' (%s)."
			% [lineages.size(), cap_l, ev_name, ev_id]
		],
	}


## Evicts weakest unprotected lineages (extinct first, then active `< 100.0` renown) until
## `dao_lineages.size() < cap`. Cleans up role indices, holder cache entries, and S2 dirty flags
## identically to [method DaoLineages._evict_one_lineage].
static func evict_to_fit(db: WorldDB, cap: int) -> Array[String]:
	var evicted: Array[String] = []
	if db == null or cap < 1:
		return evicted
	var led_rec: Dictionary = WorldLedgers.ensure(db)
	var lineages: Dictionary = led_rec["dao_lineages"] as Dictionary
	var dirty: bool = false
	while lineages.size() >= cap:
		var ev_id: String = pick_evictable_id(db, lineages)
		if ev_id == "":
			break
		var ev_v: Variant = lineages.get(ev_id, null)
		if typeof(ev_v) == TYPE_DICTIONARY:
			var ev_d: Dictionary = ev_v as Dictionary
			var ev_members: Array = Array(ev_d.get("member_ids", []))
			lineages.erase(ev_id)
			DaoLineages._role_idx_drop_lineage(db, ev_id, ev_d, lineages.size())
			DaoLineages._mark_all_lineage_holders_s2_dirty(db, ev_id, ev_members)
		else:
			lineages.erase(ev_id)
		var idx_ev_v: Variant = DaoLineages._holders_by_db.get(db.get_instance_id(), null)
		if idx_ev_v is Dictionary:
			(idx_ev_v as Dictionary).erase(ev_id)
		evicted.append(ev_id)
		dirty = true
	if dirty:
		led_rec["dao_lineages"] = lineages
		db.put("world", led_rec)
	return evicted
