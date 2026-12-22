class_name NpcAgencyTierFast
extends RefCounted
## Satellite native bridge and featured-cast cache helper for `NpcAgencyEngine.build_tier_context`.
## Delegates per-season tier-context construction to `WorldSimCore::build_tier_context_native`
## with zero circular references back to `NpcAgencyEngine` and zero `db._*` accesses.


## Resolves and caches the featured cast roster set keyed on `cast_doc` identity and
## `arrived_featured` length/tail inside [param db_c]. Returns the cached Dictionary directly
## (callers that need an isolated copy duplicate it themselves).
static func resolve_featured_cast_set(
	db_c: Dictionary,
	world_tbl: Dictionary,
	cast_doc: Dictionary,
	cast_state_id: String
) -> Dictionary:
	var cast_st_v: Variant = world_tbl.get(cast_state_id, null)
	var cast_st: Dictionary = cast_st_v as Dictionary if cast_st_v is Dictionary else {}
	var arr_feat_v: Variant = cast_st.get("arrived_featured", null)
	var arr_feat_len: int = (arr_feat_v as Array).size() if arr_feat_v is Array else 0
	var arr_feat_last: String = (
		str((arr_feat_v as Array)[arr_feat_len - 1])
		if arr_feat_len > 0
		else ""
	)
	if (
		db_c.has("featured_cast_set")
		and is_same(db_c.get("featured_cast_doc", null), cast_doc)
		and int(db_c.get("featured_arr_len", -1)) == arr_feat_len
		and str(db_c.get("featured_arr_last", "")) == arr_feat_last
	):
		return db_c["featured_cast_set"] as Dictionary

	var built_fc: Dictionary = {}
	var base_fc_v: Variant = cast_doc.get("featured_cast", null)
	if base_fc_v is Array:
		for raw_ck in base_fc_v as Array:
			var ck: String = raw_ck as String if raw_ck is String else str(raw_ck)
			ck = ck.strip_edges()
			if ck != "":
				built_fc[ck] = true
	if arr_feat_v is Array:
		for raw_ck in arr_feat_v as Array:
			var ck: String = raw_ck as String if raw_ck is String else str(raw_ck)
			ck = ck.strip_edges()
			if ck != "":
				built_fc[ck] = true
	db_c["featured_cast_doc"] = cast_doc
	db_c["featured_arr_len"] = arr_feat_len
	db_c["featured_arr_last"] = arr_feat_last
	db_c["featured_cast_set"] = built_fc
	return built_fc


## Builds the Formula E and Mortal-Play tier context via `WorldSimCore::build_tier_context_native`.
## Returns an empty Dictionary if native returns empty so the caller falls back cleanly to GDScript.
static func build_native(
	core: RefCounted,
	db: WorldDB,
	world_tbl: Dictionary,
	people_tbl: Dictionary,
	abs_season: int,
	ctx: Dictionary,
	fast_native_ties: bool,
	featured_cast_set: Dictionary,
	senior_rank_set: Dictionary,
	rank_aliases: Dictionary,
	reveal_att: int,
	rate_rival: int,
	rate_enmity: int,
	has_tie_rates: bool,
	arcs_record_id: String,
	cycles_state_id: String,
	prodigy_cycle_id: String,
	top_rating_cutoff: int
) -> Dictionary:
	var skip_ties: bool = fast_native_ties and db.is_agency_native_ready()
	var is_observer: bool = bool(ctx.get("is_observer_mode", false))
	var pl_id: String = ""
	var player_alive: bool = false
	if not is_observer:
		pl_id = str(ctx.get("player_id", "")).strip_edges()
		if pl_id == "":
			pl_id = db.player_id()
		if pl_id != "":
			var pl_rec_v: Variant = people_tbl.get(pl_id, null)
			player_alive = pl_rec_v is Dictionary and bool((pl_rec_v as Dictionary).get("alive", false))
			if not player_alive:
				pl_id = ""

	var params := {
		"world_tbl": world_tbl,
		"people_tbl": people_tbl,
		"abs_season": abs_season,
		"fast_native_ties": fast_native_ties,
		"skip_ties": skip_ties,
		"featured_cast_set": featured_cast_set,
		"arcs_record_id": arcs_record_id,
		"cycles_state_id": cycles_state_id,
		"prodigy_cycle_id": prodigy_cycle_id,
		"relic_owner_pids": db.relic_owner_pids_view(),
		"is_observer_mode": is_observer,
		"player_id": pl_id,
		"senior_rank_set": senior_rank_set,
		"rank_aliases": rank_aliases,
		"reveal_att": reveal_att,
		"rate_rival": rate_rival,
		"rate_enmity": rate_enmity,
		"has_tie_rates": has_tie_rates,
		"top_rating_cutoff": top_rating_cutoff,
	}

	var ratings_obj: Variant = ctx.get("ratings", null)
	if ratings_obj is RatingService:
		params["has_top50_override"] = true
		params["top50_rating_pids"] = (ratings_obj as RatingService).top50_living_pids(top_rating_cutoff)
	else:
		params["has_top50_override"] = false
		var ratings_tbl: Dictionary = db.table_view(RatingService.TABLE)
		if not ratings_tbl.is_empty():
			params["ratings_tbl"] = ratings_tbl

	if not skip_ties:
		db.ensure_agency_tie_index()
		params["tie_idx_view"] = db.agency_tie_index_view()
		if fast_native_ties:
			db.ensure_person_slots()
			var pslot: Dictionary = db.person_slots_view()
			if not pslot.is_empty():
				params["person_slot"] = pslot

	if player_alive:
		if db.is_tie_index_ready():
			params["tie_index"] = db.tie_index_view()
			params["ties_tbl"] = db.table_view("ties")
		else:
			params["player_ties"] = db.ties_of_any(pl_id)
		var quests_tbl: Dictionary = db.table_view("quests")
		if not quests_tbl.is_empty():
			params["quests_tbl"] = quests_tbl
		var stories_tbl: Dictionary = db.table_view("event_stories")
		if not stories_tbl.is_empty():
			params["stories_tbl"] = stories_tbl

	var out_v: Variant = core.call(&"build_tier_context_native", params)
	if not (out_v is Dictionary):
		return {}
	var out: Dictionary = out_v as Dictionary
	if out.is_empty():
		return {}
	if fast_native_ties and not skip_ties:
		out["_slot_tie_static_mask"] = db.ensure_agency_slot_tie_static_mask()
		if not out.has("_hostile_soft_slots"):
			out["_hostile_soft_slots"] = PackedInt32Array()
	return out
