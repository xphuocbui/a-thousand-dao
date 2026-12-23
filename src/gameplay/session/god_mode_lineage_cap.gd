extends RefCounted
## Pure cap-lookup and deterministic eviction helper for God Mode Dao-lineage creation
## (`design/gdd/dynamic-ages-and-lineages.md` Rule 10, ADR-0017 Addendum).
##
## Keeps `god_mode_ops.gd` strictly within its line-count baseline. When `dao_lineages.size() >= cap`
## (reading `dao_lineage_cap` from `GameData.dynamic_ages()` instead of hardcoding `128`), picks the
## weakest genuinely extinct lineage (`0` living members across both `member_ids` and live
## `people.dao_lineage_id` / `su_mon_lineage_id` references), preferring `renown_points < 100.0`
## first, while never evicting any active lineage (`living_members > 0`) or a living player's lineage.

const _PROTECTED_ACTIVE_RENOWN_POINTS: float = 100.0


## Reads the configured continental Dao lineage cap from [param s]'s `GameData.dynamic_ages()`.
static func configured_cap(s: GameSession) -> int:
	if s != null and s.gd != null:
		var da: Dictionary = s.gd.dynamic_ages()
		if da.has("dao_lineage_cap"):
			return maxi(1, int(da["dao_lineage_cap"]))
	return DaoLineages.MAX_LINEAGES


## Purely selects the single best genuinely extinct lineage ID to evict from [param lineages]
## without mutating [param db]. Checks both `member_ids` and live `people.dao_lineage_id` /
## `su_mon_lineage_id` holders so active lineages are never misclassified as extinct.
## Returns `""` when every lineage still has at least one living member or contains a living player.
static func pick_evictable_id(db: WorldDB, lineages: Dictionary) -> String:
	if db == null or lineages.is_empty():
		return ""
	var people_tbl: Dictionary = db.table_view("people")
	var player_id: String = db.player_id()
	var has_pl: bool = player_id != ""
	var living_holders: Dictionary = {}
	for raw_p in db.living_raw():
		if typeof(raw_p) != TYPE_DICTIONARY:
			continue
		var pd: Dictionary = raw_p as Dictionary
		if pd.get("alive") != true:
			continue
		var b_lid: String = str(pd.get("dao_lineage_id", "")).strip_edges()
		if b_lid != "":
			living_holders[b_lid] = true
		var s_lid: String = str(pd.get("su_mon_lineage_id", "")).strip_edges()
		if s_lid != "":
			living_holders[s_lid] = true

	var best_ext_id: String = ""
	var best_ext_prot: int = 2
	var best_ext_tier: int = 999
	var best_ext_pts: float = 1e18
	var best_ext_yr: int = 999999999

	for raw_lid in lineages:
		var lid: String = raw_lid as String if raw_lid is String else str(raw_lid)
		var lv: Variant = lineages[raw_lid]
		if typeof(lv) != TYPE_DICTIONARY:
			return lid
		var ld: Dictionary = lv as Dictionary
		if living_holders.has(lid):
			continue
		var living_n: int = 0
		var has_living_player: bool = false
		var m_arr_v: Variant = ld.get("member_ids", null)
		if typeof(m_arr_v) == TYPE_ARRAY:
			for raw_m in m_arr_v as Array:
				var mp_v: Variant = people_tbl.get(raw_m, null)
				if typeof(mp_v) == TYPE_DICTIONARY and (mp_v as Dictionary).get("alive") == true:
					living_n += 1
					if has_pl and (raw_m == player_id or (mp_v as Dictionary).get("is_player") == true):
						has_living_player = true
						break
		if has_living_player or living_n > 0:
			continue
		var r_tier: int = int(ld.get("renown", 0))
		var pts: float = float(ld.get("renown_points", ld.get("legacy", 0.0)))
		var yr: int = int(ld.get("founded_year", 0))
		var ext_prot: int = 1 if pts >= _PROTECTED_ACTIVE_RENOWN_POINTS else 0
		if (
			best_ext_id == ""
			or ext_prot < best_ext_prot
			or (ext_prot == best_ext_prot and r_tier < best_ext_tier)
			or (ext_prot == best_ext_prot and r_tier == best_ext_tier and not is_equal_approx(pts, best_ext_pts) and pts < best_ext_pts)
			or (ext_prot == best_ext_prot and r_tier == best_ext_tier and is_equal_approx(pts, best_ext_pts) and yr < best_ext_yr)
			or (ext_prot == best_ext_prot and r_tier == best_ext_tier and is_equal_approx(pts, best_ext_pts) and yr == best_ext_yr and lid < best_ext_id)
		):
			best_ext_id = lid
			best_ext_prot = ext_prot
			best_ext_tier = r_tier
			best_ext_pts = pts
			best_ext_yr = yr
	return best_ext_id


## Evicts weakest extinct lineages (preferring `renown_points < 100.0` first) until `dao_lineages.size() < cap`.
## Cleans up role indices, holder cache entries, and S2 dirty flags identically to [method DaoLineages._evict_one_lineage].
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
