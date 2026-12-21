class_name Families
extends RefCounted
## Families (user decision 2026-11-21): World Generation rule 8's families at the start and Living World Tick rule 5's
## births, both writing NPC Relationships' kin records (parent and child, and children of the same parent).
##
##   Families.cfg(gd)                                   # world_generation.json "families"
##   Families.link(gd, db, child, parent, season)       # parent_id, surname, kin with the parent and the siblings
##   Families.pick_parent(gd, db, idx, region, age, key) # a living ordinary person who may take one more child
##   Families.at_start(gd, db, seed_s, season)          # the start's keyed kin_share of the random cultivators

const FILE := "world_generation"
const _QCommon := preload("res://src/gameplay/session/query_common.gd")
## Default target share of eligible random-fill adults (age >= 30, non-monastic) paired as `dao_lu` at worldgen
## (overridden by `world_generation.json:marriage.worldgen_target_married_share`).
const WORLDGEN_MARRIAGE_SHARE := 0.25
const WORLDGEN_MARRIAGE_MIN_AGE := 30.0
const WORLDGEN_MARRIAGE_MAX_AGE_GAP := 45.0
const _MARITAL_UNAVAILABLE := ["married", "vowed", "vowed_widow", "solitary"]
const _COMPOUND_SURNAMES: PackedStringArray = DaoLineages.COMPOUND_SURNAMES


## The families block: kin_share, parent_age_gap, children_max, birth_share.
static func cfg(gd: GameData) -> Dictionary:
	return gd.file(FILE).get("families", {}) if gd != null else {}


## The marriage block from `world_generation.json`: worldgen & procedural marriage tuning knobs.
static func marriage_cfg(gd: GameData) -> Dictionary:
	if gd == null:
		return {}
	var raw: Variant = gd.file(FILE).get("marriage", {})
	return raw as Dictionary if raw is Dictionary else {}


## Returns the eligible living `dao_lu` co-parent record for [param parent] and a child of
## [param child_age], enforcing `families.parent_age_gap` (default 18: co-parent age >=
## child_age + parent_age_gap). Returns `{}` when no eligible co-parent exists.
static func eligible_co_parent(
	gd: GameData, db: WorldDB, parent: Dictionary, child_age: float = 16.0
) -> Dictionary:
	if db == null or gd == null or parent.is_empty() or not Ties.enabled(gd):
		return {}
	var pid: String = str(parent.get("id", ""))
	if pid == "":
		return {}
	var spouse_id: String = Ties.dao_lu_of(db, pid)
	if spouse_id == "" or spouse_id == pid:
		return {}
	if db.has_dirty_ages():
		db.sync_age(spouse_id)
	var spouse: Dictionary = db.peek_record("people", spouse_id)
	if spouse.is_empty() or not bool(spouse.get("alive", false)) or bool(spouse.get("is_beast", false)):
		return {}
	var min_age: float = child_age + float(cfg(gd).get("parent_age_gap", 18))
	if float(spouse.get("age", 0.0)) < min_age:
		return {}
	return spouse


## [param name]'s surname from the names list (the longest that fits, for two-word surnames), or its first word.
static func surname_of(gd: GameData, name: String) -> String:
	var trimmed: String = name.strip_edges()
	if trimmed == "":
		return ""
	var best: String = ""
	if gd != null:
		for s in gd.names().get("surnames", []):
			var sn: String = str(s)
			if trimmed.begins_with(sn + " ") and sn.length() > best.length():
				best = sn
	for cs in _COMPOUND_SURNAMES:
		if trimmed.begins_with(cs + " ") and cs.length() > best.length():
			best = cs
	return best if best != "" else trimmed.split(" ")[0]


## Returns true when [param a] and [param b] share the same family surname (`đồng tính bất hôn`)
## or non-empty `clan_id`, supporting both single-word and compound Hán-Việt surnames.
static func shares_surname(gd: GameData, a: Dictionary, b: Dictionary) -> bool:
	var ca: String = str(a.get("clan_id", "")).strip_edges().to_lower()
	var cb: String = str(b.get("clan_id", "")).strip_edges().to_lower()
	if ca != "" and ca == cb:
		return true
	var sa: String = surname_of(gd, str(a.get("name", ""))).strip_edges().to_lower()
	var sb: String = surname_of(gd, str(b.get("name", ""))).strip_edges().to_lower()
	return sa != "" and sa == sb


## [param name] with its surname replaced by [param surname].
static func with_surname(gd: GameData, name: String, surname: String) -> String:
	return surname + name.substr(surname_of(gd, name).length())


## Makes [param child] the child of [param parent]: parent_id, the parent's surname (unless [param keep_name]), and
## kin with the parent and with each living child of the same parent ([param idx] from [method index]: its lists are
## kept up to date; {} scans the living).
static func link(
	gd: GameData,
	db: WorldDB,
	child: Dictionary,
	parent: Dictionary,
	season: int,
	keep_name: bool = false,
	idx: Dictionary = {}
) -> void:
	var cid: String = str(child.id)
	var pid: String = str(parent.id)
	var sibs: Array = []
	var seen_sibs := {cid: true}
	if not idx.is_empty():
		for raw_sid in idx.kids.get(pid, []):
			var sid_s: String = str(raw_sid)
			if sid_s != "" and not seen_sibs.has(sid_s):
				seen_sibs[sid_s] = true
				sibs.append(sid_s)
		# Also consult co-parent children of `pid` (stored separately from primary `children_max`).
		for raw_csid in db.co_children_of(pid):
			var csid_s: String = str(raw_csid)
			if csid_s != "" and not seen_sibs.has(csid_s):
				seen_sibs[csid_s] = true
				sibs.append(csid_s)
	else:
		for raw_sid in db.all_children_of(pid):
			var sid_s: String = str(raw_sid)
			if sid_s != "" and not seen_sibs.has(sid_s):
				seen_sibs[sid_s] = true
				sibs.append(sid_s)
	for sid in sibs:
		if str(sid) != cid:
			Ties.add_pinned(gd, db, cid, str(sid), "kin", season, true)
	if not idx.is_empty():
		if not idx.kids.has(pid):
			idx.kids[pid] = []
		idx.kids[pid].append(cid)
		var ok_cache: Variant = idx.get("_ok_star")
		if ok_cache is Array and (idx.kids[pid] as Array).size() >= int(idx.get("_ok_cap", 3)):
			(ok_cache as Array).erase(parent)
	child["parent_id"] = pid
	db.note_child(pid, cid)
	if not keep_name:
		_rename_line(gd, db, child, surname_of(gd, str(parent.get("name", ""))), idx, 0)
	Ties.add_pinned(gd, db, pid, cid, "kin", season, true)


## Links [param child] to [param parent] via [method link] and, if [param parent] has an eligible
## living `dao_lu` spouse meeting `families.parent_age_gap` (or an explicit [param co_parent_id_override]),
## also records a pinned `kin` tie with the second parent and all living children (primary AND co-parent)
## of that spouse without altering `parent_id` or primary `children_max` counts.
## Pass `co_parent_id_override = ""` to force the clean single-parent path.
## Returns the co-parent spouse id when linked, else `""`.
static func link_with_spouse(
	gd: GameData,
	db: WorldDB,
	child: Dictionary,
	parent: Dictionary,
	season: int,
	keep_name: bool = false,
	idx: Dictionary = {},
	co_parent_id_override: Variant = null
) -> String:
	link(gd, db, child, parent, season, keep_name, idx)
	if db == null or gd == null or not Ties.enabled(gd):
		return ""
	var cid: String = str(child.id)
	var pid: String = str(parent.id)
	var spouse_id: String = ""
	if co_parent_id_override is String:
		spouse_id = (co_parent_id_override as String).strip_edges()
	else:
		var sp_rec: Dictionary = eligible_co_parent(gd, db, parent, float(child.get("age", 16.0)))
		spouse_id = str(sp_rec.get("id", ""))
	if spouse_id == "" or spouse_id == cid or spouse_id == pid:
		return ""
	var spouse: Dictionary = db.peek_record("people", spouse_id)
	if spouse.is_empty() or not bool(spouse.get("alive", false)) or bool(spouse.get("is_beast", false)):
		return ""
	Ties.add_pinned(gd, db, spouse_id, cid, "kin", season, true)
	child["co_parent_id"] = spouse_id
	db.note_co_child(spouse_id, cid)
	for half_sib in db.all_children_of(spouse_id):
		var hsid: String = str(half_sib)
		if hsid != "" and hsid != cid and bool(db.peek_record("people", hsid).get("alive", false)):
			Ties.add_pinned(gd, db, cid, hsid, "kin", season, true)
	return spouse_id


## Minimum parent-minus-child age gap for player adoption / child registration (Codex #20, Opus P2-7).
const PLAYER_CHILD_MIN_AGE_GAP := 12.0


## Reads `families.player_child_min_age_gap` from `session_actions.json` (default [constant PLAYER_CHILD_MIN_AGE_GAP]).
static func player_child_min_age_gap(gd: GameData = null) -> float:
	if gd != null:
		var fcfg: Variant = gd.session().get("families", null)
		if fcfg is Dictionary and (fcfg as Dictionary).has("player_child_min_age_gap"):
			return float((fcfg as Dictionary).get("player_child_min_age_gap", PLAYER_CHILD_MIN_AGE_GAP))
	return PLAYER_CHILD_MIN_AGE_GAP


static func _is_ancestor_of(db: WorldDB, maybe_ancestor_id: String, desc_id: String) -> bool:
	if db == null or maybe_ancestor_id == "" or desc_id == "":
		return false
	var stack: Array = [desc_id]
	var visited: Dictionary = {desc_id: true}
	var steps: int = 0
	while not stack.is_empty() and steps < 64:
		steps += 1
		var cur_id: String = str(stack.pop_back())
		var rec: Dictionary = db.peek_record("people", cur_id)
		if rec.is_empty():
			continue
		for pk in ["parent_id", "co_parent_id", "biological_parent_id"]:
			var par_id: String = str(rec.get(pk, "")).strip_edges()
			if par_id == "":
				continue
			if par_id == maybe_ancestor_id:
				return true
			if not visited.has(par_id):
				visited[par_id] = true
				stack.append(par_id)
	return false


## Pure read-only validation helper for [method register_player_child] and [method GameSession.adoptable_child_candidates]
## (Codex #20, Opus P2-7). Enforces age gap (`child.age < player.age - 12`), realm cap (`child.realm <= player.realm`),
## cycle/ancestor/spouse/master exclusion, no overwriting living parents unless orphaned, and disciple/orphan provenance.
## Returns `{ok, reason, parent_id, co_parent_id, child_id, kind, is_disciple, is_orphan}`.
static func can_register_player_child(
	db: WorldDB,
	player: Variant,
	child_id: String,
	kind: String = "adopted",
	gd: GameData = null
) -> Dictionary:
	var norm_kind: String = kind.strip_edges().to_lower()
	if norm_kind == "":
		norm_kind = "adopted"
	var fail := func(rsn: String, pid: String = "", cid_s: String = "") -> Dictionary:
		return {
			"ok": false,
			"reason": rsn,
			"parent_id": pid,
			"co_parent_id": "",
			"child_id": cid_s,
			"kind": norm_kind,
			"is_disciple": false,
			"is_orphan": false,
		}
	if db == null:
		return fail.call("no_db", "", child_id.strip_edges())
	var player_id: String = ""
	var player_age: float = -1.0
	var player_realm: int = -1
	if player is Character:
		var pc: Character = player as Character
		player_id = pc.id
		player_age = pc.age
		player_realm = pc.realm_index
	elif player is Dictionary:
		var pd: Dictionary = player as Dictionary
		player_id = str(pd.get("id", ""))
		if pd.has("age"):
			player_age = float(pd.get("age", 0.0))
		if pd.has("realm_index"):
			player_realm = int(pd.get("realm_index", 0))
	elif player is String:
		player_id = (player as String).strip_edges()
	var cid: String = child_id.strip_edges()
	if player_id == "":
		return fail.call("invalid_player", "", cid)
	if norm_kind != "adopted" and norm_kind != "biological":
		return fail.call("invalid_kind", player_id, cid)
	if db.has_dirty_ages():
		db.sync_age(player_id)
		if cid != "":
			db.sync_age(cid)
	var parent_rec: Dictionary = db.peek_record("people", player_id)
	if parent_rec.is_empty() or not bool(parent_rec.get("alive", false)) or bool(parent_rec.get("is_beast", false)):
		return fail.call("ineligible_parent", player_id, cid)
	if player_age < 0.0:
		player_age = float(parent_rec.get("age", 0.0))
	if player_realm < 0:
		player_realm = int(parent_rec.get("realm_index", 0))
	if cid == "" or cid == player_id:
		return fail.call("invalid_child", player_id, cid)
	var child_rec: Dictionary = db.peek_record("people", cid)
	if child_rec.is_empty() or not bool(child_rec.get("alive", false)) or bool(child_rec.get("is_beast", false)):
		return fail.call("ineligible_child", player_id, cid)
	if bool(child_rec.get("is_player", false)):
		return fail.call("ineligible_child", player_id, cid)

	# Reject existing child, spouse, master, or lineage cycle/ancestor.
	if str(child_rec.get("parent_id", "")) == player_id or str(child_rec.get("co_parent_id", "")) == player_id:
		return fail.call("already_child", player_id, cid)
	var spouse_id_live: String = Ties.dao_lu_of(db, player_id)
	if spouse_id_live == cid:
		return fail.call("cannot_adopt_spouse", player_id, cid)
	if Ties.master_of(db, player_id) == cid or str(parent_rec.get("master_id", "")) == cid:
		return fail.call("cannot_adopt_master", player_id, cid)
	if _is_ancestor_of(db, cid, player_id) or _is_ancestor_of(db, player_id, cid):
		return fail.call("lineage_cycle", player_id, cid)

	# Age gap & realm cap guards.
	var min_age_gap: float = player_child_min_age_gap(gd)
	var child_age: float = float(child_rec.get("age", 0.0))
	if child_age >= player_age - min_age_gap:
		return fail.call("child_too_old", player_id, cid)
	var child_realm: int = int(child_rec.get("realm_index", 0))
	if child_realm > player_realm:
		return fail.call("child_realm_above_parent", player_id, cid)

	var spouse_id: String = ""
	if norm_kind == "biological":
		if spouse_id_live == "" or spouse_id_live == player_id or spouse_id_live == cid:
			return fail.call("no_living_dao_lu", player_id, cid)
		if db.has_dirty_ages():
			db.sync_age(spouse_id_live)
		var sp_rec: Dictionary = db.peek_record("people", spouse_id_live)
		if sp_rec.is_empty() or not bool(sp_rec.get("alive", false)) or bool(sp_rec.get("is_beast", false)):
			return fail.call("no_living_dao_lu", player_id, cid)
		if _is_ancestor_of(db, cid, spouse_id_live):
			return fail.call("lineage_cycle", player_id, cid)
		if child_age >= float(sp_rec.get("age", 0.0)) - min_age_gap:
			return fail.call("child_too_old_for_spouse", player_id, cid)
		spouse_id = spouse_id_live

	# Existing living parent check (refuse overwriting a living parent unless orphaned).
	var prev_parent: String = str(child_rec.get("parent_id", "")).strip_edges()
	var prev_co_parent: String = str(child_rec.get("co_parent_id", "")).strip_edges()
	var has_living_parent: bool = false
	if prev_parent != "" and prev_parent != player_id and (spouse_id == "" or prev_parent != spouse_id):
		var pr_rec: Dictionary = db.peek_record("people", prev_parent)
		if not pr_rec.is_empty() and bool(pr_rec.get("alive", false)):
			has_living_parent = true
	if prev_co_parent != "" and prev_co_parent != player_id and (spouse_id == "" or prev_co_parent != spouse_id):
		var cpr_rec: Dictionary = db.peek_record("people", prev_co_parent)
		if not cpr_rec.is_empty() and bool(cpr_rec.get("alive", false)):
			has_living_parent = true
	if has_living_parent:
		return fail.call("has_living_parent", player_id, cid)

	var is_disciple: bool = Ties.master_of(db, cid) == player_id or str(child_rec.get("master_id", "")) == player_id
	var is_orphan: bool = not has_living_parent
	if norm_kind == "adopted" and not is_disciple and not is_orphan:
		return fail.call("not_disciple_or_orphan", player_id, cid)

	return {
		"ok": true,
		"reason": "",
		"parent_id": player_id,
		"co_parent_id": spouse_id,
		"child_id": cid,
		"kind": norm_kind,
		"is_disciple": is_disciple,
		"is_orphan": is_orphan,
	}


## Opt-in player child registration (Council P1-6, Codex #20, Opus P2-7): links living non-beast [param child_id] as the
## player's child (`"adopted"` for formal disciple/orphan adoption, or `"biological"` requiring a
## living `dao_lu` spouse co-parent), enforces age/realm/lineage/living-parent safeguards, sets parent/lineage metadata,
## preserves co-parent indexes cleanly, and calls `db.note_child` so [method KarmicRules.heir_candidates] exposes the
## `"child"` / `"child & disciple"` path without altering automatic NPC birth filtering (`index` / `index_star`).
## [param player] may be a [Character], a people record [Dictionary], or a person id [String].
## Returns `{ok, reason, parent_id, co_parent_id, child_id, kind}`.
static func register_player_child(
	db: WorldDB,
	player: Variant,
	child_id: String,
	kind: String = "adopted",
	gd: GameData = null,
	season: int = 0,
	keep_name: bool = true
) -> Dictionary:
	var chk: Dictionary = can_register_player_child(db, player, child_id, kind, gd)
	if not bool(chk.get("ok", false)):
		return {
			"ok": false,
			"reason": str(chk.get("reason", "ineligible")),
			"parent_id": str(chk.get("parent_id", "")),
			"co_parent_id": "",
			"child_id": str(chk.get("child_id", child_id.strip_edges())),
			"kind": str(chk.get("kind", kind)),
		}
	var player_id: String = str(chk.parent_id)
	var cid: String = str(chk.child_id)
	var norm_kind: String = str(chk.kind)
	var spouse_id: String = str(chk.co_parent_id)
	var parent_rec: Dictionary = db.peek_record("people", player_id)
	var player_name: String = (
		(player as Character).name
		if player is Character
		else (str((player as Dictionary).get("name", "")) if player is Dictionary else "")
	)
	if player_name == "":
		player_name = str(parent_rec.get("name", ""))
	var child_rec: Dictionary = db.get_record("people", cid)

	# Collect existing siblings before updating child indices.
	var existing_sibs: Array = []
	var seen_sibs: Dictionary = {cid: true}
	for raw_sid in db.all_children_of(player_id):
		var sid_s: String = str(raw_sid)
		if sid_s != "" and not seen_sibs.has(sid_s):
			seen_sibs[sid_s] = true
			existing_sibs.append(sid_s)
	if spouse_id != "":
		for raw_hsid in db.all_children_of(spouse_id):
			var hsid_s: String = str(raw_hsid)
			if hsid_s != "" and not seen_sibs.has(hsid_s):
				seen_sibs[hsid_s] = true
				existing_sibs.append(hsid_s)

	var prev_parent: String = str(child_rec.get("parent_id", ""))
	if norm_kind == "adopted" and prev_parent != "" and prev_parent != player_id and str(child_rec.get("biological_parent_id", "")) == "":
		child_rec["biological_parent_id"] = prev_parent

	db.sync_purse(cid)
	child_rec["parent_id"] = player_id
	child_rec["child_kind"] = norm_kind
	child_rec["lineage_parent_id"] = player_id
	if spouse_id != "":
		child_rec["co_parent_id"] = spouse_id
	if not keep_name and player_name != "":
		var parent_sn: String = surname_of(gd, player_name)
		if parent_sn != "":
			child_rec["name"] = with_surname(gd, str(child_rec.get("name", "")), parent_sn)
	db.put("people", child_rec)
	db.note_child(player_id, cid)
	if spouse_id != "":
		db.note_co_child(spouse_id, cid)
	elif str(child_rec.get("co_parent_id", "")) != "":
		db.note_co_child(str(child_rec["co_parent_id"]), cid)

	if gd != null and Ties.enabled(gd):
		Ties.add_pinned(gd, db, player_id, cid, "kin", season, true)
		if spouse_id != "":
			Ties.add_pinned(gd, db, spouse_id, cid, "kin", season, true)
		for sid_s in existing_sibs:
			if bool(db.peek_record("people", str(sid_s)).get("alive", false)):
				Ties.add_pinned(gd, db, cid, str(sid_s), "kin", season, true)

	return {
		"ok": true,
		"reason": "",
		"parent_id": player_id,
		"co_parent_id": spouse_id,
		"child_id": cid,
		"kind": norm_kind,
	}


## Transitions any surviving living `dao_lu` spouse of [param dead] to `"vowed_widow"`
## (if elderly/aged) or `"widowed_open"` (if young/prime or player), setting `late_spouse`
## and `late_dao_lu`. Returns the list of surviving spouse ids updated.
static func apply_widow_transition(gd: GameData, db: WorldDB, dead: Dictionary) -> Array:
	var updated: Array = []
	if db == null or dead.is_empty():
		return updated
	var dead_id: String = str(dead.get("id", ""))
	if dead_id == "":
		return updated
	var close: Dictionary = TieTick.close_ties(db, dead_id)
	var spouses: Array = Array(close.get("dao_lu", []))
	if spouses.is_empty():
		return updated
	if db.has_dirty_ages():
		db.flush_all_ages()
	var dead_name: String = str(dead.get("name", dead_id))
	var dead_ck: String = str(dead.get("cast_key", "")).strip_edges()
	var dead_ref: String = dead_ck if dead_ck != "" else dead_id
	var now_s: int = Ties.now(db)
	var d_year: int = int(dead.get("death_year", dead.get("died_year", -1)))
	var d_season: int = int(dead.get("death_season", dead.get("died_season", -1)))
	if d_year < 0:
		@warning_ignore("integer_division")
		d_year = int(now_s / 4) if now_s > 0 else 1200
	if d_season < 0 or d_season > 3:
		d_season = posmod(now_s, 4) if now_s >= 0 else 0
	for raw_spid in spouses:
		var spid: String = str(raw_spid)
		if spid == "" or spid == dead_id:
			continue
		var sp: Dictionary = db.get_record("people", spid)
		if sp.is_empty() or not bool(sp.get("alive", false)) or bool(sp.get("is_beast", false)):
			continue
		if bool(sp.get("is_player", false)):
			sp["marital_status"] = "widowed_open"
		else:
			var vab: String = str(sp.get("visual_age_band", "")).strip_edges().to_lower()
			var is_aged: bool = (
				vab == "elderly"
				or bool(sp.get("aged_old", false))
				or _QCommon.is_elderly_visage(gd, sp)
			)
			if not is_aged and gd != null and sp.has("age"):
				var rl: int = int(sp.get("realm_index", 0))
				var life: float = maxf(1.0, float(gd.realm(rl).get("lifespan", 120.0)))
				if float(sp.get("age", 0.0)) >= 0.70 * life:
					is_aged = true
			sp["marital_status"] = "vowed_widow" if is_aged else "widowed_open"
		db.sync_purse(spid)
		sp["late_spouse"] = dead_name
		sp["late_dao_lu"] = dead_ref
		if str(sp.get("spouse_id", "")).strip_edges() == dead_id:
			sp["spouse_id"] = ""
		db.put("people", sp)
		NpcMemories.record_memory(
			db,
			spid,
			"widowed",
			"widowed:%s:%d:%d" % [dead_id, d_year, d_season],
			"mem.widowed",
			{
				"other_id": dead_id,
				"other_name": dead_name,
				"other": dead_name,
				"place_id": str(sp.get("location_id", "")),
				"sect_id": str(sp.get("sect_id", "")),
				"detail": "spouse_died",
			},
			d_year,
			d_season
		)
		updated.append(spid)
	return updated


static func _rename_line(
	gd: GameData, db: WorldDB, p: Dictionary, surname: String, idx: Dictionary, depth: int
) -> void:
	p["name"] = with_surname(gd, str(p.get("name", "")), surname)
	if depth > 8 or idx.is_empty():
		return
	for cid in idx.kids.get(str(p.id), []):
		var k: Dictionary = db.get_record("people", str(cid))
		if not k.is_empty():
			_rename_line(gd, db, k, surname, idx, depth + 1)


static func _append_kid(kids: Dictionary, par: String, cid: String) -> void:
	if par == "":
		return
	if not kids.has(par):
		kids[par] = [cid]
	else:
		(kids[par] as Array).append(cid)


static func _filter_eligible(src: Array, kids: Dictionary, min_age: float, cap: int, check_alive_age: bool) -> Array:
	var ok: Array = []
	for p in src:
		if check_alive_age and (not bool(p.get("alive", true)) or float(p.get("age", 0.0)) < min_age):
			continue
		var klist: Variant = kids.get(str(p.id))
		if klist == null or (klist as Array).size() < cap:
			ok.append(p)
	return ok


## An index for [method pick_parent] and [method link]: {kids: {parent id: [living child ids]}, by_region: {region id:
## [eligible people]}}. Parents are ordinary people only (no beast, no player, no fixed cast), living.
static func index(db: WorldDB) -> Dictionary:
	var kids := {}
	var by_region := {}
	var place_region: Dictionary = WorldEconomy.place_region_map(db)
	for p in db.living_raw():
		if not bool(p.get("alive", true)):
			continue
		_append_kid(kids, str(p.get("parent_id", "")), str(p.id))
		if bool(p.get("is_beast", false)) or bool(p.get("is_player", false)) or p.has("cast_key"):
			continue
		var rid: String = str(place_region.get(str(p.get("location_id", "")), ""))
		if not by_region.has(rid):
			by_region[rid] = [p]
		else:
			(by_region[rid] as Array).append(p)
	var everyone: Array = []
	for rid in by_region:
		everyone.append_array(by_region[rid])
	return {"kids": kids, "by_region": by_region, "all": everyone}


## Fast single-pass index for seasonal births (region == "*" only): skips place_region/by_region and pre-builds _ok_star.
## When [param living_opt] is non-empty, iterates that pre-built array instead of calling [method WorldDB.living_raw].
static func index_star(gd: GameData, db: WorldDB, child_age: float = 16.0, living_opt: Array = []) -> Dictionary:
	var c: Dictionary = cfg(gd)
	var min_age: float = child_age + float(c.get("parent_age_gap", 18))
	var cap: int = int(c.get("children_max", 3))
	var kids := {}
	var eligible: Array = []
	for p in living_opt if not living_opt.is_empty() else db.living_raw():
		if not bool(p.get("alive", true)):
			continue
		var par_v: Variant = p.get("parent_id", "")
		if par_v != null:
			_append_kid(kids, par_v if par_v is String else str(par_v), str(p.id))
		if (
			not bool(p.get("is_beast", false))
			and not bool(p.get("is_player", false))
			and not p.has("cast_key")
			and float(p.get("age", 0.0)) >= min_age
		):
			eligible.append(p)
	return index_from_prebuilt(kids, eligible, min_age, cap)


## Builds an [method index_star]-compatible index from pre-collected S2 `kids` and `eligible` collections
## (zero extra 5,000-NPC scan during S4 intake; bit-identical to [method index_star]).
static func index_from_prebuilt(kids: Dictionary, eligible: Array, min_age: float, cap: int) -> Dictionary:
	var ok_s: Array = eligible.duplicate() if kids.is_empty() else _filter_eligible(eligible, kids, min_age, cap, false)
	return {"kids": kids, "by_region": {}, "all": eligible, "_ok_star": ok_s, "_ok_min_age": min_age, "_ok_cap": cap}


## A parent for a child of [param age] in region [param region] ("*": anywhere, for a birth): at least parent_age_gap older, fewer than
## children_max children, picked by [param key] among those eligible ({} when none). [method link] counts the child.
static func pick_parent(gd: GameData, idx: Dictionary, region: String, age: float, key: String) -> Dictionary:
	var c: Dictionary = cfg(gd)
	var min_age: float = age + float(c.get("parent_age_gap", 18))
	var cap: int = int(c.get("children_max", 3))
	var ok: Array
	if region == "*":
		var cached_ok: Variant = idx.get("_ok_star")
		if (
			cached_ok is Array
			and is_equal_approx(float(idx.get("_ok_min_age", -1.0)), min_age)
			and int(idx.get("_ok_cap", -1)) == cap
		):
			ok = cached_ok as Array
		else:
			ok = _filter_eligible(idx.all, idx.kids, min_age, cap, true)
			idx["_ok_star"] = ok
			idx["_ok_min_age"] = min_age
			idx["_ok_cap"] = cap
	else:
		ok = _filter_eligible(idx.by_region.get(region, []), idx.kids, min_age, cap, true)
	return {} if ok.is_empty() else ok[RngUtils.keyed_index(key, ok.size())]


## World Generation rule 8, Families: a keyed kin_share of the random cultivators (created_by worldgen, by id order)
## each get a parent of their region, followed by deterministic zero-spawn `dao_lu` pairing of eligible
## random-fill non-monastic adults (`age >= 30`). Returns the number of parent-child kin links made.
static func at_start(gd: GameData, db: WorldDB, seed_s: String, season: int) -> int:
	var share: float = float(cfg(gd).get("kin_share", 0.0))
	var n: int = 0
	if share > 0.0:
		var idx: Dictionary = index(db)
		var pool: Array = db.living().filter(
			func(p):
				return (
					str(p.get("created_by", "")) == "worldgen"
					and not bool(p.get("is_beast", false))
					and str(p.get("parent_id", "")) == ""
				)
		)
		pool.sort_custom(func(a, b): return str(a.id) < str(b.id))
		for p in pool:
			if RngUtils.keyed_rng("%s:kin:%s" % [seed_s, p.id]).randf() >= share:
				continue
			var rid: String = str(db.get_record("places", str(p.get("location_id", ""))).get("region_id", ""))
			var par: Dictionary = pick_parent(gd, idx, rid, float(p.get("age", 16.0)), "%s:parent:%s" % [seed_s, p.id])
			if par.is_empty() or str(par.id) == str(p.id):
				continue
			link(gd, db, p, par, season, false, idx)
			n += 1
	if Ties.enabled(gd):
		pair_worldgen_marriages(gd, db, seed_s, season)
	seed_pre_era_spouse_anchors(gd, db, season)
	return n


## Seeds a compact Y1200 Spring `life_ledger` `marriage` anchor (`detail = "pre_era_union"`) on every
## living Special Cast member (`is_special_cast` or non-empty `cast_key`) who enters Year 1200 already
## wed to a `dao_lu` spouse, so their spouse is always established at the start of their chronicle
## before any later `widowed` beat. Fully idempotent; zero `session.rng` draws.
static func seed_pre_era_spouse_anchors(
	gd: GameData, db: WorldDB, season: int = 4800
) -> int:
	if db == null:
		return 0
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4))) if gd != null else 4
	@warning_ignore("integer_division")
	var start_year: int = int(season / spy) if season > 0 else 1200
	var ties_on: bool = (gd != null and Ties.enabled(gd)) or db.count("ties") > 0
	var people_tbl: Dictionary = db.table_view("people")
	if people_tbl.is_empty():
		return 0
	var cast_pids: Array[String] = []
	for raw_pid in people_tbl:
		var pv: Variant = people_tbl[raw_pid]
		if not (pv is Dictionary):
			continue
		var p: Dictionary = pv as Dictionary
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)):
			continue
		var is_sc: bool = bool(p.get("is_special_cast", false)) or not str(p.get("cast_key", "")).strip_edges().is_empty()
		if is_sc:
			cast_pids.append(str(raw_pid))
	cast_pids.sort()
	var seeded: int = 0
	for pid in cast_pids:
		var p: Dictionary = people_tbl[pid] as Dictionary
		var spouse_id: String = Ties.dao_lu_of(db, pid) if ties_on else ""
		if spouse_id == "":
			spouse_id = str(p.get("spouse_id", "")).strip_edges()
		if spouse_id == "" or spouse_id == pid:
			continue
		var sp_v: Variant = people_tbl.get(spouse_id, null)
		if not (sp_v is Dictionary):
			continue
		var sp: Dictionary = sp_v as Dictionary
		if not bool(sp.get("alive", false)) or bool(sp.get("is_beast", false)):
			continue
		var added: bool = NpcMemories.append_life_ledger_on_record(p, {
			"y": start_year,
			"sn": 0,
			"kind": "marriage",
			"other_id": spouse_id,
			"other_name": str(sp.get("name", spouse_id)),
			"place_id": str(p.get("location_id", "")),
			"sect_id": str(p.get("sect_id", "")),
			"item_name": "",
			"detail": "pre_era_union",
			"ev_id": "",
		})
		if added:
			seeded += 1
	return seeded


## Pairs a deterministic share (configured by `world_generation.json:marriage.worldgen_target_married_share`,
## default ~25%) of eligible random-fill non-monastic adults (`age >= 30`, opposite sex, within
## `worldgen_max_age_gap`, non-kin, non-`su_do`, same place & sect, not `cast_key`) as `dao_lu` couples
## (`marital_status = "married"`) without spawning any extra NPCs or logging chronicle events.
## Returns the number of couples formed.
static func pair_worldgen_marriages(
	gd: GameData, db: WorldDB, seed_s: String, season: int, target_share: float = -1.0
) -> int:
	if gd == null or db == null or not Ties.enabled(gd):
		return 0
	var m_cfg: Dictionary = marriage_cfg(gd)
	var eff_share: float = (
		target_share
		if target_share >= 0.0
		else float(m_cfg.get("worldgen_target_married_share", WORLDGEN_MARRIAGE_SHARE))
	)
	if eff_share <= 0.0:
		return 0
	var max_age_gap: float = float(m_cfg.get("worldgen_max_age_gap", WORLDGEN_MARRIAGE_MAX_AGE_GAP))
	var sect_policy := {}
	for raw_s in db.all("sects"):
		if raw_s is Dictionary:
			var s: Dictionary = raw_s as Dictionary
			sect_policy[str(s.get("id", ""))] = str(s.get("marriage_policy", "open")).strip_edges().to_lower()

	var buckets := {}
	var eligible_total: int = 0
	for raw_p in db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		if str(p.get("created_by", "")) != "worldgen" or str(p.get("cast_key", "")) != "":
			continue
		if float(p.get("age", 0.0)) < WORLDGEN_MARRIAGE_MIN_AGE:
			continue
		var pid: String = str(p.get("id", ""))
		if pid == "":
			continue
		var ms: String = str(p.get("marital_status", "")).strip_edges().to_lower()
		var sp_id_f: String = str(p.get("spouse_id", "")).strip_edges()
		var has_living_sp_f: bool = sp_id_f != "" and bool(db.peek_record("people", sp_id_f).get("alive", false))
		if ms in _MARITAL_UNAVAILABLE or has_living_sp_f or Ties.dao_lu_of(db, pid) != "":
			continue
		var sid: String = str(p.get("sect_id", ""))
		if sid != "" and str(sect_policy.get(sid, "open")) == "celibate_strict":
			continue
		var g: String = str(p.get("gender", "")).strip_edges().to_lower()
		if g != "male" and g != "female":
			continue
		var loc_id: String = str(p.get("location_id", ""))
		if loc_id == "":
			continue
		eligible_total += 1
		var bkey: String = "%s|%s" % [sid, loc_id]
		if not buckets.has(bkey):
			buckets[bkey] = {"male": [], "female": []}
		(buckets[bkey][g] as Array).append(p)

	if eligible_total < 2:
		return 0

	var bkeys: Array = buckets.keys()
	bkeys.sort()
	var candidate_pairs: Array = []
	var sort_peer := func(a: Dictionary, b: Dictionary) -> bool:
		var ra: int = int(a.get("realm_index", 0))
		var rb: int = int(b.get("realm_index", 0))
		if ra != rb:
			return ra < rb
		var aa: float = float(a.get("age", 0.0))
		var ab: float = float(b.get("age", 0.0))
		if not is_equal_approx(aa, ab):
			return aa < ab
		return str(a.get("id", "")) < str(b.get("id", ""))

	for bk in bkeys:
		var grp: Dictionary = buckets[bk] as Dictionary
		var males: Array = grp.male as Array
		var females: Array = grp.female as Array
		if males.is_empty() or females.is_empty():
			continue
		males.sort_custom(sort_peer)
		females.sort_custom(sort_peer)
		var used_f := {}
		for mi in males.size():
			var m: Dictionary = males[mi] as Dictionary
			var mid: String = str(m.id)
			var f_pick: Dictionary = {}
			var f_idx_pick: int = -1
			var start_fi: int = mini(mi, females.size() - 1)
			var checked: int = 0
			for delta in females.size():
				var fi: int = (start_fi + delta) % females.size()
				if used_f.has(fi):
					continue
				checked += 1
				var f: Dictionary = females[fi] as Dictionary
				var fid: String = str(f.id)
				if (
					absf(float(m.get("age", 0.0)) - float(f.get("age", 0.0))) <= max_age_gap
					and not InteractionRules.shares_kin_relation(db, mid, m, fid, f)
					and not InteractionRules.shares_su_do_relation(db, mid, m, fid, f)
					and not shares_surname(gd, m, f)
				):
					f_pick = f
					f_idx_pick = fi
					break
				if checked >= 8:
					break
			if f_idx_pick >= 0:
				used_f[f_idx_pick] = true
				candidate_pairs.append([m, f_pick])

	if candidate_pairs.is_empty():
		return 0

	var target_pairs: int = mini(
		candidate_pairs.size(),
		maxi(1, int(round(float(eligible_total) * clampf(eff_share, 0.0, 0.90) * 0.5)))
	)
	var mrng: RandomNumberGenerator = RngUtils.keyed_rng("%s:worldgen_marriages" % seed_s)
	var shuffled: Array = RngUtils.shuffled(mrng, candidate_pairs)
	var paired: int = 0
	for pair_v in shuffled:
		if paired >= target_pairs:
			break
		var pair: Array = pair_v as Array
		var a: Dictionary = pair[0] as Dictionary
		var b: Dictionary = pair[1] as Dictionary
		var aid: String = str(a.id)
		var bid: String = str(b.id)
		var res: Dictionary = Ties.add_pinned(gd, db, aid, bid, "dao_lu", season, true)
		if bool(res.get("ok", false)):
			a["marital_status"] = "married"
			b["marital_status"] = "married"
			paired += 1
	return paired
