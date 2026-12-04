class_name RatingService
extends RefCounted
## Power Rankings' ratings (design/gdd/power-rankings.md; ADR-0003): each fighter's base from a ladder panel, its
## learned offset, its state, kept in the World DB's "ratings" table under the fighter's id. Covers provisional
## ratings, panels, the season batch (matchmaking, round robins, rule 14's scheduling, rule 13's ordered apply,
## Formulas D) and world generation's coarse panels (rule 16). Behind combat_rankings.json "enabled" (off): callers
## check [method enabled].
##
## Build changes (rule 5) are detected, not signalled: [method refresh] compares each fighter's build signature
## (realm, stage, level and chiến lực, which every build change of rule 5 moves) with the one its panel ran on. Until
## each system raises its own build-change signal, a change that leaves chiến lực exactly unchanged is not seen.
##
## Usage:
## [codeblock]
## var rs := RatingService.new(gd, db)
## rs.sheet_fn = builds.sheet_of                               # NPC sheets with their Đạo Đồ
## rs.worldgen(game_seed, player, player_sheet, start_place)    # rule 16, while the game loads
## var batch: SeasonBatch = rs.plan_season(game_seed, key, year, s, player, player_sheet)
## batch.run(true)
## rs.apply_batch(batch)
## var shown: int = rs.power_number(c)                         # Formulas E
## [/codeblock]

const TABLE := "ratings"
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
## The ratings-table record holding the season work that outlives a season (the year's Kết Đan round robin).
const SEASON_RECORD := "~season"

## The state names stored on a rating record (GDD States and Transitions).
const PROVISIONAL := "provisional"
const RATED := "rated"
const STALE := "stale"
const GONE := "gone"

## The ADR-0002 keyed-stream prefix of a matchmaking draw (rule 7): game seed, season, realm, round.
const MATCH_KEY := "rankm:%d:%d:%d:%d"
## The prefix of the Kết Đan round robin's slice order (rule 8): game seed, year, season.
const KD_KEY := "rankkd:%d:%d:%d"
## The realm of the yearly Kết Đan round robin (rule 8); every-season realms come from [method top_realms].
const KD_REALM := 2
## The worker-process settings (ADR-0003 decision 13).
const WORKERS_FILE := "combat_rating_workers"
## Offline precomputed full-panel base ratings for living authored cast and beasts (Core Rule 16a).
const CAST_RATINGS_FILE := "cast_ratings"
## Build/combat data files hashed into cast_ratings.json's asset_digest beyond combat_rankings.json data_version.
const CAST_ASSET_FILES := ["combat_library", "dao", "dao_do_map", "items_sets", "items_named", "items_cong_phap", "traits", "combat_rules", "creatures_linh_thu", "creatures_linh_trung"]
## Diagram and sect-teaching data files additionally hashed into cast_asset_digest when crafting_diagrams.json:npc_use == true (npc-builds.md Rule 12).
const CAST_DIAGRAM_ASSET_FILES := ["crafting_diagrams", "sects_teaching"]
## Cluster Mastery data file additionally hashed into cast_asset_digest when dao_do_masteries.json:npc_use == true.
const CAST_MASTERY_ASSET_FILES := ["dao_do_masteries"]

var ladder: RatingLadder
## Callable(c: Character) -> StatSheet used to compile NPCs; defaults to a sheet without the Đạo Đồ.
var sheet_fn: Callable
## Problems met while rating (compile refusals, fighters off a ladder end), newest last; the caller may clear it.
var log_lines: PackedStringArray = []
var _gd: GameData
var _db: WorldDB
var _k: CombatConstants
var _knobs: Dictionary
var _compiled: Dictionary = {}     # person id -> {sig, profile, build} (NPCs only)
var _pool: RatingWorkerPool = null   # worker processes (ADR-0003 decision 13); null: threads
var _pool_checked := false
var _max_fights: Dictionary = {}   # "start_k:step:stop:fights" -> PanelSearch.max_fights
var _min_fights: Dictionary = {}   # "start_k:step:stop:fights" -> exact minimum possible fights
var _prebuilt := false
var _plan_sigs: Dictionary = {}    # person id -> build_sig while a plan runs (nothing changes during one)
var _planning := false
var _spy: float = 4.0
var _natal_sig_step: float = 0.5
var _n_realms: int = 5
var _top_realms: Array = []
var _hash_core: Object = null
var _active_ids: Dictionary = {}   # person id -> true for rating records not yet confirmed GONE
var _active_synced: bool = false
var _tracked_table_count: int = -1
## Monotonically incremented whenever rating records mutate via [RatingService] so [GameQuery.rankings]
## can validate its cache without scanning all rows in [constant TABLE] on every hit.
var table_version: int = 0


## [param db] holds the ratings table; the ladder and knobs come from [param gd].
func _init(gd: GameData, db: WorldDB) -> void:
	_gd = gd
	_db = db
	ladder = RatingLadder.from_game_data(gd)
	_knobs = ladder.data
	_k = CombatConstants.from_game_data(gd)
	_spy = maxf(1.0, float(_gd.cultivation_rules().get("seasons_per_year", 4)))
	_natal_sig_step = maxf(0.01, float(_gd.world_gen().get("npc_builds", {}).get("natal_sig_step", 0.5)))
	var r_cnt: int = _gd.realms().size()
	_n_realms = maxi(1, r_cnt if r_cnt > 0 else ladder.realm_count())
	_top_realms = top_realms(_gd)
	_hash_core = FightBackend.get_core()
	sheet_fn = func(c: Character) -> StatSheet: return StatSheet.build_combat(c, _gd, _db, null)


## Derives the every-season round-robin realms dynamically from [param gd] (realms >= 0 with
## `match_fights[r] == 0` in the upper tier, or the top two realms of `cultivation_realms.json`).
static func top_realms(gd: GameData = null) -> Array:
	if gd == null:
		return [3, 4]
	var mf: Array = Array(gd.file(RatingLadder.DATA_FILE).get("match_fights", []))
	var nr: int = gd.realms().size()
	if nr <= 0:
		nr = mf.size()
	if nr <= 0:
		return [3, 4]
	if mf.size() == nr:
		var out: Array = []
		var floor_r: int = maxi(0, nr - 2)
		for r in range(floor_r, nr):
			if int(mf[r]) == 0:
				out.append(r)
		if not out.is_empty():
			return out
	var fallback: Array = []
	for r in range(maxi(0, nr - 2), nr):
		fallback.append(r)
	return fallback


func _max_realm() -> int:
	return maxi(0, _n_realms - 1)


## The feature flag (combat_rankings.json "enabled").
func enabled() -> bool:
	return bool(_knobs.get("enabled", false))


## A knob from combat_rankings.json (for callers and tests).
func knob(key: String) -> Variant:
	return _knobs.get(key)


## [param c]'s rating record, made Provisional (Formulas G) when it has none. Fields: base, offset, n, state, realm
## (of its base), version (the data version its base was measured on), sig (the build signature its panel ran on),
## seeds (the season and per-rung fight counts that keep panel seeds distinct within a season).
func ensure(c: Character) -> Dictionary:
	return _ensure(c.id, c.realm_index, c.stage)


func _ensure(id: String, realm: int, stage: int) -> Dictionary:
	var rec: Dictionary = _db.get_record(TABLE, id)
	if rec.is_empty():
		var r: int = clampi(realm, 0, _max_realm())
		rec = {"id": id, "base": _snap(ladder.provisional(r, stage, _gd)), "offset": 0.0, "n": 0, "state": PROVISIONAL,
			"realm": r, "version": str(_knobs.get("data_version", "")), "sig": "", "seeds": {"season": -1, "counts": {}}}
		_db.put(TABLE, rec)
		_active_ids[id] = true
		table_version += 1
		if _active_synced:
			_tracked_table_count = _db.count(TABLE)
	return rec


## After a load: re-snaps every stored base and offset to 0.1. Godot's JSON parse does not give back every double
## bit-exact (14.7 can return a bit off), and snapping both versions of a number gives the same double, so a reloaded
## game rates exactly as one never saved (AC-PR-48).
func normalise_loaded() -> void:
	for rec in _db.all(TABLE):
		if rec.has("base"):
			rec["base"] = _snap(float(rec.base))
			rec["offset"] = _snap(float(rec.offset))
			if rec.has("prev"):
				rec["prev"] = _snap(float(rec.prev))
			rec["n"] = int(rec.get("n", 0))
	table_version += 1


## [param c]'s rating, base + offset (Core Rules rule 2).
func rating(c: Character) -> float:
	var rec: Dictionary = ensure(c)
	return float(rec.base) + float(rec.offset)


## The rating of the fighter with id [param id] (0 when it has no record).
func rating_of(id: String) -> float:
	var rec: Dictionary = _db.get_record(TABLE, id)
	return 0.0 if rec.is_empty() else float(rec.base) + float(rec.offset)


## [param c]'s shown power number (Formulas E).
func power_number(c: Character) -> int:
	return ladder.power_number(rating(c))


## Marks [param c] Stale after a build change (Core Rules rule 5); its rating stands until its panel runs.
func mark_stale(c: Character) -> void:
	var rec: Dictionary = ensure(c)
	if str(rec.state) == RATED:
		rec["state"] = STALE
		table_version += 1


func _stable_hash(s: String) -> int:
	if _hash_core != null:
		return int(_hash_core.call(&"stable_hash_probe", s))
	return RngUtils.stable_hash(s)


## A person record's build signature (rule 5): a hash of what a build change changes — realm, stage, level, talents
## (without khí vận: AC-PR-08), linh căn, each technique's layer, the slotted techniques, the equipped items' records
## and slots, opened đạo văn, capabilities, perks, Natal state, diagram, and companions. Strictly excludes finite
## consumables (`talisman_pouch`, `slotted_talismans`, `slotted_phu_bao`; `talismans.md:142`, `AC-NB-22`) and `bt_fate`.
## Not chiến lực: it moves with injury, and a technique's mastery moves every season, neither of which is a build change.
## Numbers are normalised so a save and load (ints back as floats) leaves it unchanged.
func build_sig(person: Dictionary) -> String:
	var pid: Variant = person.get("id", "")
	if _planning and _plan_sigs.has(pid):
		return _plan_sigs[pid]
	var layers := {}
	var techs_v: Variant = person.get("techniques", null)
	if techs_v is Dictionary:
		var techs: Dictionary = techs_v as Dictionary
		for k in techs:
			var tv: Variant = techs[k]
			layers[str(k)] = int((tv as Dictionary).get("layer", 0)) if tv is Dictionary else 0
	var talents := {}
	var raw_talents: Variant = person.get("thien_phu", null)
	if raw_talents is Dictionary:
		var td: Dictionary = raw_talents as Dictionary
		for tk in td:
			var tks: String = str(tk)
			if tks == "khi_van":
				continue
			var tv2: Variant = td[tk]
			if typeof(tv2) == TYPE_FLOAT:
				var tf: float = tv2
				talents[tks] = int(tf) if (is_finite(tf) and tf == floorf(tf) and absf(tf) < 1e15) else tf
			else:
				talents[tks] = tv2
	var worn: Array = []
	var raw_eq: Variant = person.get("equipped", null)
	if raw_eq is Array:
		var eq_arr: Array = raw_eq as Array
		var eq_n: int = eq_arr.size()
		if eq_n == 1:
			worn.append(_norm_dict(_db.get_record("items", str(eq_arr[0]))))
		elif eq_n > 1:
			var eq: Array[String] = []
			eq.resize(eq_n)
			for i in eq_n:
				eq[i] = str(eq_arr[i])
			eq.sort()
			worn.resize(eq_n)
			for i in eq_n:
				worn[i] = _norm_dict(_db.get_record("items", eq[i]))
	var nat_id: String = str(person.get("natal_item_id", ""))
	var raw_lc: Variant = person.get("linh_can", null)
	var norm_lc: Variant = _norm_dict(raw_lc as Dictionary) if raw_lc is Dictionary else {}
	var raw_aux: Variant = person.get("aux_tech", null)
	var norm_aux: Variant = _norm_array(raw_aux as Array) if raw_aux is Array else []
	var raw_slots: Variant = person.get("equip_slots", null)
	var norm_slots: Variant = _norm_dict(raw_slots as Dictionary) if raw_slots is Dictionary else {}
	var raw_tree: Variant = person.get("tree_nodes", null)
	var norm_tree: Variant = _norm_array(raw_tree as Array) if raw_tree is Array else []
	var raw_caps: Variant = person.get("capabilities", null)
	var norm_caps: Variant = _norm_array(raw_caps as Array) if raw_caps is Array else []
	var raw_perks: Variant = person.get("perks", null)
	var norm_perks: Variant = _norm_array(raw_perks as Array) if raw_perks is Array else []
	var parts: Array = [
		int(person.get("realm_index", 0)),
		int(person.get("stage", 0)),
		int(person.get("level", 0)),
		talents,
		norm_lc,
		layers,
		person.get("main_tech", ""),
		norm_aux,
		person.get("second_tech", ""),
		norm_slots,
		norm_tree,
		norm_caps,
		norm_perks,
		nat_id,
		worn,
	]
	if nat_id != "":
		var nat_paused: bool = bool(person.get("natal_paused", false))
		var nat_bucket: int = BuildGenerator.natal_sig_bucket(_gd, person, Ties.now(_db) if _db != null else 0)
		parts.append(["natal", nat_bucket, nat_paused])
	# Q4b (AC-GL-16, formations.md Rule 9): for the player, track `diagram_preset_foreseen` (falling back to
	# legacy `diagram` on pre-migration dicts); NPCs keep `diagram`. Editing `diagram_preset_foreseen` invalidates `build_sig`.
	var dg_v: Variant = null
	if bool(person.get("is_player", false)):
		if person.has("diagram_preset_foreseen"):
			dg_v = person.get("diagram_preset_foreseen", null)
		else:
			dg_v = person.get("diagram", null)
	else:
		dg_v = person.get("diagram", null)
	if dg_v is Dictionary and not (dg_v as Dictionary).is_empty():
		var dg: Dictionary = dg_v as Dictionary
		parts.append([str(dg.get("id", "")), int(dg.get("level", 1)), _norm_array(Array(dg.get("placement", []))), bool(dg.get("lay", true))])
	var comp_sig: Array = _companion_sig(person)
	if not comp_sig.is_empty():
		parts.append(comp_sig)
	# System #39 The Way (ADR-0016 Decision 5): append normalized ways_unlocked & way_nodes_open when non-empty
	# so pre-M3 cast_ratings.json signatures remain bit-identical while any Way glimpse or node buy invalidates cache.
	var raw_ways_u: Variant = person.get("ways_unlocked", null)
	var raw_way_nodes: Variant = person.get("way_nodes_open", null)
	var has_ways_u: bool = raw_ways_u is Array and not (raw_ways_u as Array).is_empty()
	var has_way_nodes: bool = raw_way_nodes is Dictionary and not (raw_way_nodes as Dictionary).is_empty()
	if has_ways_u or has_way_nodes:
		var norm_ways_u: Array = Character.normalize_ways_unlocked(raw_ways_u) if has_ways_u else []
		var norm_way_nodes: Dictionary = {}
		if has_way_nodes:
			var clean_wn: Dictionary = Character.normalize_way_nodes_open(raw_way_nodes)
			var wkeys: Array = clean_wn.keys()
			wkeys.sort()
			for wk in wkeys:
				var arr_i: Array = Array(clean_wn[wk]).duplicate()
				arr_i.sort()
				norm_way_nodes[str(wk)] = arr_i
		parts.append(["ways", norm_ways_u, norm_way_nodes])
	# R15b The Avatar Walks (5th Dao slot): include non-empty avatar_way_id so taking or changing the 5th Way
	# invalidates cached ratings while keeping empty/absent avatar_way_id signatures bit-identical.
	var raw_avatar_way: Variant = person.get("avatar_way_id", "")
	var avatar_way_s: String = str(raw_avatar_way).strip_edges() if raw_avatar_way != null else ""
	if avatar_way_s != "":
		parts.append(["avatar_way", avatar_way_s])
	# Đạo Đồ Cluster Mastery: append normalized dao_do_masteries only when non-empty so existing
	# player/NPC build_sig hashes (and all 1,769 precomputed cast_ratings.json entries) stay bit-identical.
	var raw_masteries: Variant = person.get("dao_do_masteries", null)
	if raw_masteries is Dictionary and not (raw_masteries as Dictionary).is_empty():
		var norm_masteries: Dictionary = Character.normalize_dao_do_masteries(raw_masteries)
		if not norm_masteries.is_empty():
			parts.append(["masteries", norm_masteries])
	var sig := str(_stable_hash(JSON.stringify(parts, "", true)))
	if _planning:
		_plan_sigs[pid] = sig
	return sig


## Deterministic companion combat state signature (spirit-beasts.md Rule 9 & AC-SB-19):
## hashes `ngu_thu` level, every owned beast's combat state (incl. resolved primary element), and every
## insect colony's priority-ordered combat state. Empty when the fighter has no companions and `ngu_thu == 0`.
func _companion_sig(person: Dictionary) -> Array:
	var skills_v: Variant = person.get("skills", null)
	var ngu_thu_lv: int = 0
	if skills_v is Dictionary:
		var nt_v: Variant = (skills_v as Dictionary).get("ngu_thu", null)
		if nt_v is Dictionary:
			ngu_thu_lv = int((nt_v as Dictionary).get("level", 0))
		elif nt_v is int or nt_v is float:
			ngu_thu_lv = int(nt_v)
	var raw_beasts_v: Variant = person.get("beasts", null)
	var has_beasts: bool = raw_beasts_v is Array and not (raw_beasts_v as Array).is_empty()
	var raw_cols_v: Variant = person.get("insect_colonies", null)
	var has_cols: bool = raw_cols_v is Array and not (raw_cols_v as Array).is_empty()
	if ngu_thu_lv == 0 and not has_beasts and not has_cols:
		return []
	var beasts_sig: Array = []
	if has_beasts:
		var src_b: Array = raw_beasts_v as Array
		var raw_beasts: Array[String] = []
		raw_beasts.resize(src_b.size())
		for i in src_b.size():
			raw_beasts[i] = str(src_b[i])
		raw_beasts.sort()
		for bid in raw_beasts:
			var brec: Dictionary = _db.peek_record("people", bid) if _db != null else {}
			if brec.is_empty():
				beasts_sig.append([bid, false])
				continue
			var combat_v: Variant = brec.get("combat", {})
			var strikes: String = str((combat_v as Dictionary).get("strikes", "")) if combat_v is Dictionary else ""
			var btags: Array = BeastKeeper.beast_tags(brec)
			btags.sort()
			beasts_sig.append([
				bid,
				bool(brec.get("alive", false)),
				int(brec.get("realm_index", 0)),
				int(brec.get("stage", 0)),
				int(brec.get("loyalty", 0)),
				int(brec.get("injured_seasons", 0)) > 0,
				bool(brec.get("is_natal", false)),
				int(floor(float(brec.get("bond_years", 0.0)) * 4.0 + 1e-9)),
				bool(brec.get("active_in_combat", true)),
				BeastKeeper.beast_family_id(_gd, brec),
				BeastKeeper.beast_primary_element(_gd, brec),
				strikes,
				btags,
			])
	var colonies_sig: Array = []
	if has_cols:
		for raw_col in (raw_cols_v as Array):
			if not (raw_col is Dictionary):
				continue
			var col: Dictionary = raw_col as Dictionary
			colonies_sig.append([
				str(col.get("id", "")),
				str(col.get("species_id", "")),
				int(col.get("tier", 0)),
				int(col.get("count", 1)),
				str(col.get("mode", "maintain")),
				int(col.get("deploy_count", 0)),
				bool(col.get("sovereign", false)),
			])
	if ngu_thu_lv == 0 and beasts_sig.is_empty() and colonies_sig.is_empty():
		return []
	return ["companions", ngu_thu_lv, beasts_sig, colonies_sig]


## [param v] with every whole-number float made an int, recursively (JSON gives back 3 as 3.0).
static func _norm(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			var f: float = v
			if is_finite(f) and f == floorf(f) and absf(f) < 1e15:
				return int(f)
			return v
		TYPE_ARRAY:
			return _norm_array(v as Array)
		TYPE_DICTIONARY:
			return _norm_dict(v as Dictionary)
	return v


static func _norm_array(arr: Array) -> Array:
	var idx := 0
	for elem in arr:
		var t: int = typeof(elem)
		if t == TYPE_INT or t == TYPE_STRING or t == TYPE_BOOL:
			idx += 1
			continue
		if t == TYPE_FLOAT:
			var ef: float = elem
			if is_finite(ef) and ef == floorf(ef) and absf(ef) < 1e15:
				var out: Array = arr.duplicate()
				out[idx] = int(ef)
				for j in range(idx + 1, arr.size()):
					out[j] = _norm(arr[j])
				return out
		elif t == TYPE_ARRAY:
			var na: Array = _norm_array(elem as Array)
			if not is_same(na, elem):
				var out2: Array = arr.duplicate()
				out2[idx] = na
				for j in range(idx + 1, arr.size()):
					out2[j] = _norm(arr[j])
				return out2
		elif t == TYPE_DICTIONARY:
			var nd: Dictionary = _norm_dict(elem as Dictionary)
			if not is_same(nd, elem):
				var out3: Array = arr.duplicate()
				out3[idx] = nd
				for j in range(idx + 1, arr.size()):
					out3[j] = _norm(arr[j])
				return out3
		idx += 1
	return arr


static func _norm_dict(d: Dictionary) -> Dictionary:
	if d.is_empty():
		return d
	var out := {}
	for k in d:
		var val: Variant = d[k]
		var t: int = typeof(val)
		var nk: String = k if typeof(k) == TYPE_STRING else str(k)
		if t == TYPE_FLOAT:
			var vf: float = val
			out[nk] = int(vf) if (is_finite(vf) and vf == floorf(vf) and absf(vf) < 1e15) else vf
		elif t == TYPE_ARRAY:
			out[nk] = _norm_array(val as Array)
		elif t == TYPE_DICTIONARY:
			out[nk] = _norm_dict(val as Dictionary)
		else:
			out[nk] = val
	return out


## Brings every person's rating record up to date with the World DB (States and Transitions): a new fighter becomes
## Provisional; a dead one Gone; one at a new realm Provisional there, its offset carried (Edge Cases); a Rated one
## whose build signature or data version changed Stale; a Provisional one's base follows its stage (Formulas G).
func refresh(season_key: int = -1) -> void:
	if not _active_synced or _db.count(TABLE) != _tracked_table_count:
		_active_ids.clear()
		for rec: Dictionary in _db.all(TABLE):
			var rid: String = str(rec.get("id", ""))
			if rid != "" and rid != SEASON_RECORD and str(rec.get("state", "")) != GONE:
				_active_ids[rid] = true
		_active_synced = true
	var liv: Array = _db.living_raw()
	for p: Dictionary in liv:
		if season_key >= 0 and int(p.get("joined_season", -1)) == season_key:
			continue   # created by an event after this season's plan: it joins the next one (AC-PR-48)
		var r_p: Dictionary = refresh_person(p)
		if r_p.is_empty() or str(r_p.get("state", "")) == GONE:
			_active_ids.erase(str(p.id))
	var liv_dict: Dictionary = _db.living_table_view()
	var dead_active: Array = []
	for aid_v in _active_ids:
		if not liv_dict.has(aid_v):
			var aid: String = str(aid_v)
			var p_d: Dictionary = _db.peek_record("people", aid)
			if p_d.is_empty():
				continue
			if season_key >= 0 and int(p_d.get("joined_season", -1)) == season_key:
				continue
			var gone_rec: Dictionary = refresh_person(p_d)
			if gone_rec.is_empty() or str(gone_rec.get("state", "")) == GONE:
				dead_active.append(aid_v)
	for aid_v in dead_active:
		_active_ids.erase(aid_v)
	if not _compiled.is_empty():
		var dead_comp: Array = []
		for cid_v in _compiled:
			if not liv_dict.has(cid_v):
				var p_c: Dictionary = _db.peek_record("people", str(cid_v))
				if not p_c.is_empty() and not (season_key >= 0 and int(p_c.get("joined_season", -1)) == season_key) and not bool(p_c.get("alive", true)):
					dead_comp.append(cid_v)
		for cid_v in dead_comp:
			refresh_person(_db.peek_record("people", str(cid_v)))
	_tracked_table_count = _db.count(TABLE)


## [method refresh] for one person record; returns its rating record (empty for a dead person never rated).
func refresh_person(p: Dictionary) -> Dictionary:
	var id: String = str(p.id)
	if not bool(p.get("alive", true)):
		var gone: Dictionary = _db.get_record(TABLE, id)
		if not gone.is_empty():
			if str(gone.get("state", "")) != GONE:
				gone["state"] = GONE
				table_version += 1
		_compiled.erase(id)
		return gone
	var realm: int = clampi(int(p.get("realm_index", 0)), 0, _max_realm())
	var stage: int = int(p.get("stage", 0))
	var rec: Dictionary = _ensure(id, realm, stage)
	var state: String = str(rec.state)
	if state == GONE:
		return rec
	if int(rec.realm) != realm:
		rec["state"] = PROVISIONAL
		rec["realm"] = realm
		rec["base"] = _snap(ladder.provisional(realm, stage, _gd))
		table_version += 1
	elif state == PROVISIONAL:
		var next_base: float = _snap(ladder.provisional(realm, stage, _gd))
		if float(rec.get("base", 0.0)) != next_base:
			rec["base"] = next_base
			table_version += 1
	elif state == RATED and (str(rec.get("version", "")) != str(_knobs.get("data_version", "")) or str(rec.get("sig", "")) != build_sig(p)):
		rec["state"] = STALE
		table_version += 1
	return rec


## What [method refresh_person] would say about [param p], without changing anything (ADR-0006 decision 1: reads
## never change the world): {state, base, offset}, a new Dictionary. A person with no record yet reads as Provisional
## at its realm and stage.
func peek_person(p: Dictionary) -> Dictionary:
	var rec: Dictionary = _db.get_record(TABLE, str(p.id))
	var realm: int = clampi(int(p.get("realm_index", 0)), 0, _max_realm())
	var stage: int = int(p.get("stage", 0))
	if rec.is_empty():
		var state0: String = GONE if not bool(p.get("alive", true)) else PROVISIONAL
		return {"state": state0, "base": _snap(ladder.provisional(realm, stage, _gd)), "offset": 0.0}
	var out := {"state": str(rec.state), "base": float(rec.base), "offset": float(rec.offset)}
	if not bool(p.get("alive", true)) or out.state == GONE:
		out.state = GONE
		return out
	if int(rec.realm) != realm or out.state == PROVISIONAL:
		out.state = PROVISIONAL
		out.base = _snap(ladder.provisional(realm, stage, _gd))
	elif out.state == RATED and (str(rec.get("version", "")) != str(_knobs.get("data_version", "")) or str(rec.get("sig", "")) != build_sig(p)):
		out.state = STALE
	return out


## Runs a panel for [param c] now (the player's synchronous panel, ADR-0003 decision 5): compiles it, searches its
## realm's ladder (warm from its rating when it already has a base at this realm, else cold; [param coarse] for a
## world-generation coarse search) and sets its base, applying offset_keep once. Returns {ok, base, fights, probes} or
## {ok: false, errors}.
func run_panel(c: Character, sheet: StatSheet, game_seed: int, season: int, coarse: bool = false) -> Dictionary:
	var errors: Array = []
	if c.has_capability(16) and c.has_capability(17):
		errors.append("Capabilities #16 (Vạn Thú Đồng Tâm) and #17 (Thú Hồn Hợp Thể) are mutually exclusive (AC-EF-32).")
		return {"ok": false, "errors": errors}
	var bf: Dictionary = FighterCompiler.character_build_file(c, _gd, _db, sheet, [], {"for_ranking": true})
	var pay: Dictionary = Diagrams.panel_payload(_gd, c, sheet)
	if not pay.is_empty():
		bf["diagram"] = pay
	var p: RefCounted = _compile_bf(bf, errors)
	if p == null:
		return {"ok": false, "errors": errors}
	var rec: Dictionary = ensure(c)
	var r: int = clampi(c.realm_index, 0, _max_realm())
	_prebuild(null)
	var res: Dictionary = panel(p, r, rec, game_seed, season, coarse)
	_set_base(rec, float(res.base), r, coarse, build_sig(_db.peek_record("people", c.id)))
	return {"ok": true, "base": rec.base, "fights": res.fights, "probes": res.probes}


## Formulas B for a compiled fighter [param p] ([FighterProfile] or [code]NativeProfile[/code]) at realm [param r],
## from its record [param rec] (whose per-season seed counts it continues). Public for tests.
func panel(p: RefCounted, r: int, rec: Dictionary, game_seed: int, season: int, coarse: bool) -> Dictionary:
	var warm: bool = _is_warm(rec, r, coarse)
	var start_k: int = ladder.nearest_rung(r, float(rec.base) + float(rec.offset)) if warm else 0
	if int(rec.seeds.season) != season:
		rec["seeds"] = {"season": season, "counts": {}}
	return panel_core(p, r, str(rec.id), warm, start_k, coarse, rec.seeds.counts, game_seed, season)


## The search with real fights against realm [param r]'s rungs, seeded per rule 13 / ADR-0003 decision 4
## ("rankp:<game seed>:<season>:<fighter>:<realm>:<rung>" plus the fight's index among this fighter's fights against
## that rung this season, kept in [param counts], which it advances). Touches no shared state, so a batch runs it on
## worker threads once the realm's rungs are prebuilt ([method RatingLadder.prebuild]).
func panel_core(p: RefCounted, r: int, fid: String, warm: bool, start_k: int, coarse: bool, counts: Dictionary,
		game_seed: int, season: int) -> Dictionary:
	if FightBackend.is_native_available() and ladder.is_ready_for_native():
		var out: Array = FightBackend.run_panels_batch(
			[{
				"profile": p,
				"id": fid,
				"realm": r,
				"warm": warm,
				"start_k": start_k,
				"coarse": coarse,
				"counts": counts,
			}],
			ladder, _knobs, game_seed, season, _k, 0
		)
		if out.size() == 1 and out[0] is Dictionary and not (out[0] as Dictionary).is_empty():
			var item: Dictionary = out[0] as Dictionary
			var new_counts: Dictionary = item["counts"] as Dictionary
			counts.clear()
			for ck in new_counts:
				counts[ck] = new_counts[ck]
			return item["result"] as Dictionary
	var step: int = int(_knobs.warm_step) if warm else int(_knobs.cold_step)
	var fights: int = int(_knobs.coarse_probe_fights) if coarse else int(_knobs.probe_fights)
	var stop: int = int(_knobs.coarse_bracket) if coarse else 1
	var probe := func(k: int, n: int) -> float:
		var rung: FighterProfile = ladder.rung_profile(r, k)
		var key := str(k)
		var base_seed: int = RngUtils.stable_hash("rankp:%d:%d:%s:%d:%d" % [game_seed, season, fid, r, k])
		var s := 0.0
		for i in n:
			var idx: int = int(counts.get(key, 0))
			counts[key] = idx + 1
			s += fight_score(p, rung, base_seed + idx, i % 2 == 0)
		return s
	return PanelSearch.search(probe, ladder.ladder(r), ladder.k_max, start_k, step, stop, fights, float(_knobs.prior_games), ladder.k_min)


## One fight's score for [param p] against [param q]: 1 a win, 0.5 a draw or the time limit, 0 a loss; [param p] is
## side A when [param as_a]. Accepts [FighterProfile] or [code]NativeProfile[/code] handles and runs through
## [FightBackend] (ADR-0015 Decision 7; CombatService keeps per-call errors, so it is not shared across threads).
func fight_score(p: RefCounted, q: RefCounted, fight_seed: int, as_a: bool) -> float:
	if NativeFightPack.is_native_profile(p) and NativeFightPack.is_native_profile(q):
		var core: Object = FightBackend.get_core()
		var nk: RefCounted = NativeFightPack.pack_constants_cached(core, _k) if core != null else null
		if nk != null:
			var raw: Dictionary = FightBackend.run_native_handles(p if as_a else q, q if as_a else p, nk, fight_seed, Fight.Order.COIN, {}, false)
			if raw.is_empty() or (raw.has("error") and str(raw["error"]) != ""):
				push_error("RatingService.fight_score: FightBackend.run_native_handles failed (%s)" % str(raw.get("error", "empty")))
				return 0.5
			if bool(raw.get("timed_out", false)) or int(NativeFightUnpack._to_ending(raw.get("ending", FightResult.Ending.DRAW))) == int(FightResult.Ending.FLIGHT):
				return 0.5
			var win: int = int(NativeFightUnpack._to_winner(raw.get("winner", FightResult.Winner.DRAW)))
			if win == int(FightResult.Winner.A):
				return 1.0 if as_a else 0.0
			if win == int(FightResult.Winner.B):
				return 0.0 if as_a else 1.0
			return 0.5
	var res: FightResult = FightBackend.run(p if as_a else q, q if as_a else p, _k, fight_seed, Fight.Order.COIN, {}, false)
	if res == null:
		push_error("RatingService.fight_score: FightBackend.run returned null (backend=%s)" % FightBackend.kind_name(FightBackend.resolved()))
		return 0.5
	match res.win_code():
		"A":
			return 1.0 if as_a else 0.0
		"B":
			return 0.0 if as_a else 1.0
	return 0.5


## One Market Auction mirror duel (`"m"` wave, market.md Rule 11 & AC-MK-13a) between immutable profiles
## [param p_a] (current build) and [param p_b] (with candidate item), swapping sides when [param swap_sides] is true
## and returning `[win_code ("A"/"B"/"D"), a_hp_frac, b_hp_frac]` in un-swapped `(A, B)` coordinates.
func mirror_duel(p_a: RefCounted, p_b: RefCounted, fight_seed: int, swap_sides: bool) -> Array:
	return _MarketAuctions.run_mirror_duel(p_a, p_b, _k, fight_seed, swap_sides)


## Formulas D's K for a fighter with [param n] rated fights.
func k_factor(n: int) -> float:
	return maxf(float(_knobs.K_min), float(_knobs.K_0) / (1.0 + float(n) / float(_knobs.n_half)))


## Formulas D for one rated fight that [param a] scored [param s_a] in against [param b]: both offsets move from the
## ratings and n as they stand (both read before either changes), clamped to ±offset_cap and stored to 0.1; both n
## rise by 1.
func apply_fight(a: Dictionary, b: Dictionary, s_a: float) -> void:
	var ra: float = float(a.base) + float(a.offset)
	var rb: float = float(b.base) + float(b.offset)
	var ka: float = k_factor(int(a.n))
	var kb: float = k_factor(int(b.n))
	var e_a: float = PanelSearch.expected(ra, rb)
	var cap: float = float(_knobs.offset_cap)
	a["offset"] = _snap(clampf(float(a.offset) + ka * (s_a - e_a), -cap, cap))
	b["offset"] = _snap(clampf(float(b.offset) + kb * ((1.0 - s_a) - (1.0 - e_a)), -cap, cap))
	a["n"] = int(a.n) + 1
	b["n"] = int(b.n) + 1
	table_version += 1


# --- The season batch ---------------------------------------------------------------------------------------------

## Plans season [param season_key]'s batch (rule 14), after [method refresh]: the player's panel, the Stale and
## Provisional panels (higher realm, then the player's region, then id), the Nguyên Anh and Hóa Thần round robin,
## matchmaking (rule 7, on the ratings as they stand now) and the Kết Đan slice (rule 8, dealt at the year's first
## planning). Compiles on this (the main) thread and prebuilds the rungs the panels need. [param player] may be null.
## [param budget] overrides season_fight_budget (a season inside a multi-season command, GameSession).
func plan_season(game_seed: int, season_key: int, year: int, season_in_year: int, player: Character,
		player_sheet: StatSheet, budget: int = -1) -> SeasonBatch:
	_planning = true
	_plan_sigs = {}
	var b: SeasonBatch = _plan(game_seed, season_key, year, season_in_year, player, player_sheet, budget)
	_planning = false
	_plan_sigs = {}
	return b


func _plan(game_seed: int, season_key: int, year: int, season_in_year: int, player: Character,
		player_sheet: StatSheet, budget: int) -> SeasonBatch:
	refresh(season_key)
	var b := SeasonBatch.new(self)
	b.game_seed = game_seed
	b.season = season_key
	b.budget = int(_knobs.season_fight_budget) if budget < 0 else budget
	b.panel_budget = floori(float(b.budget) * float(_knobs.panel_budget_share))
	var region: String = ""
	var player_build: Dictionary = {}
	if player != null:
		region = str(_db.get_record("places", player.location_id).get("region_id", ""))
	# the player's panel first
	var min_panel_fights_sum := 0
	if player != null:
		var prec: Dictionary = ensure(player)
		if str(prec.state) == STALE or str(prec.state) == PROVISIONAL:
			player_build = FighterCompiler.character_build_file(player, _gd, _db, player_sheet, [], {"for_ranking": true})
			var player_pay: Dictionary = Diagrams.panel_payload(_gd, player, player_sheet)
			if not player_pay.is_empty():
				player_build["diagram"] = player_pay
			var pp: RefCounted = _compile_bf(player_build)
			if pp != null:
				var pq: SeasonBatch.PanelJob = _queue_panel(prec, pp, false, build_sig(_db.peek_record("people", player.id)), season_key)
				b.panels.append(pq)
				min_panel_fights_sum += _panel_min_fights(pq)
	var nr: int = _n_realms
	var waiting_hi: Array = []   # player's region, by realm 0..nr-1
	var waiting_lo: Array = []   # other regions (or when region == ""), by realm 0..nr-1
	var by_realm: Array = []
	for _ri in nr:
		waiting_hi.append([])
		waiting_lo.append([])
		by_realm.append([])
	var waiting_total := 0
	var by_id: Dictionary = {}
	var top: Array = []
	var kd_fighters: Array = []
	for x: Dictionary in _db.living_raw():
		if not bool(x.get("alive", true)) or bool(x.get("is_player", false)) or int(x.get("joined_season", -1)) == season_key:
			continue
		var id: String = str(x.id)
		var ri: int = int(x.get("realm_index", 0))
		var rrec: Dictionary = _db.get_record(TABLE, id)
		var st: String = str(rrec.get("state", ""))
		if st == STALE or st == PROVISIONAL:
			var r_bkt: int = clampi(ri, 0, nr - 1)
			var in_reg: bool = region != "" and str(_db.get_record("places", str(x.get("location_id", ""))).get("region_id", "")) == region
			if in_reg:
				(waiting_hi[r_bkt] as Array).append(x)
			else:
				(waiting_lo[r_bkt] as Array).append(x)
			waiting_total += 1
		if not bool(x.get("is_beast", false)):
			by_id[id] = x
			if ri >= 0 and ri < nr:
				(by_realm[ri] as Array).append(x)
			if _top_realms.has(ri):
				top.append(id)
			if ri == KD_REALM:
				kd_fighters.append(x)
	# Only prepare panels that can mathematically fit within panel_budget given every earlier panel's exact
	# minimum possible fight count; buckets past that point are never even sorted.
	b.waiting = b.panels.size() + waiting_total
	var by_id_less := func(x, y): return id_less(str(x.id), str(y.id))
	var panels_full := false
	for r_bkt in range(nr - 1, -1, -1):
		if panels_full:
			break
		for bucket_v in [waiting_hi[r_bkt], waiting_lo[r_bkt]]:
			if panels_full:
				break
			var bucket: Array = bucket_v as Array
			if bucket.is_empty():
				continue
			if bucket.size() > 1:
				bucket.sort_custom(by_id_less)
			for x in bucket:
				var xrec: Dictionary = _db.get_record(TABLE, str(x.id))
				var xr: int = clampi(int(xrec.realm), 0, nr - 1)
				var xwarm: bool = _is_warm(xrec, xr, false)
				var xstart_k: int = ladder.nearest_rung(xr, float(xrec.base) + float(xrec.offset)) if xwarm else 0
				var xbounds: Array = _panel_fight_bounds(xstart_k, xwarm, false)
				if min_panel_fights_sum + int(xbounds[1]) > b.panel_budget:
					panels_full = true
					break
				var p: RefCounted = _profile(x)
				if p != null:
					b.panels.append(_queue_panel(xrec, p, false, build_sig(x), season_key))
					min_panel_fights_sum += int(xbounds[0])
	_prebuild(b)
	# pair fights: round robin, matchmaking, Kết Đan slice (rule 14's order).
	# Select pairings first from rating records, then compile profiles lazily only for fighters that enter pairs.
	var met := {}
	top.sort_custom(id_less)
	# Only a prefix of at most the budget can play, and a later pair never changes an earlier one's seed, so pairs
	# past the budget are not generated (a short multi-season budget then plans quickly).
	for i in top.size():
		for j in range(i + 1, top.size()):
			if b.pairs.size() < b.budget:
				_add_pair(b, top[i], top[j], "rr", met)
	for r in nr:
		if b.pairs.size() < b.budget:
			_matchmake(b, by_realm[r] as Array, r, met)
	_kd_slice(b, kd_fighters, year, season_in_year, met)
	var failed_compile: Dictionary = {}
	var drop_count := 0
	for f in b.pairs:
		if not b.profiles.has(f.a) and not failed_compile.has(f.a):
			var pa: RefCounted = _profile(by_id[f.a])
			if pa != null:
				b.profiles[f.a] = pa
			else:
				failed_compile[f.a] = true
		if not b.profiles.has(f.b) and not failed_compile.has(f.b):
			var pb: RefCounted = _profile(by_id[f.b])
			if pb != null:
				b.profiles[f.b] = pb
			else:
				failed_compile[f.b] = true
		if failed_compile.has(f.a) or failed_compile.has(f.b):
			drop_count += 1
	if drop_count > 0:
		var kept: Array[SeasonBatch.PairFight] = []
		kept.resize(b.pairs.size() - drop_count)
		var wi := 0
		for f in b.pairs:
			if not failed_compile.has(f.a) and not failed_compile.has(f.b):
				kept[wi] = f
				wi += 1
		b.pairs = kept
	# T-2 Market Auction `"m"` mirror wave (market.md Rule 11 & AC-MK-13a): populates BOTH clone A & B in
	# b.builds AND b.profiles unconditionally (surviving pool == null thread fallback & budget == 0).
	_MarketAuctions.plan_batch_mirrors(_gd, _db, b, sheet_fn)
	_hand_to_workers(b, player_build, player.id if player != null else "")
	return b


## Applies a run batch in rule 13's fixed order: every panel by fighter id (base, then offset_keep once), then every
## pair fight by sorted ids and index (Formulas D). A fighter dead since planning, or a panel whose fighter is no
## longer at the panel's realm, is skipped.
func apply_batch(b: SeasonBatch) -> void:
	snapshot_prev()
	var done: Array = b.panels.filter(func(p): return not p.result.is_empty())
	done.sort_custom(func(x, y): return id_less(x.id, y.id))
	for p in done:
		var rec: Dictionary = _db.get_record(TABLE, p.id)
		if rec.is_empty() or not _alive(p.id) or int(rec.realm) != p.realm or str(rec.state) == GONE:
			continue
		if int(rec.get("panels", 0)) != p.panels_before:
			continue   # a panel already ran for it since planning (the player's on-open panel, Edge Cases)
		rec["seeds"] = {"season": b.season, "counts": p.counts}
		_set_base(rec, float(p.result.base), p.realm, p.coarse, p.sig)
		for pr in p.result.probes:   # Edge Cases: off the ladder's end, the id is logged
			if (int(pr[0]) == ladder.k_max and float(pr[2]) >= float(pr[1])) or (int(pr[0]) == ladder.k_min and float(pr[2]) <= 0.0):
				log_lines.append("panel of %s ran off its ladder's end (rung %d)" % [p.id, int(pr[0])])
	var fought: Array = b.pairs.filter(func(f): return f.score >= 0.0)
	fought.sort_custom(func(x, y):
		if x.a != y.a:
			return id_less(x.a, y.a)
		if x.b != y.b:
			return id_less(x.b, y.b)
		return x.index < y.index)
	for f in fought:
		if not _alive(f.a) or not _alive(f.b):
			continue
		apply_fight(_db.get_record(TABLE, f.a), _db.get_record(TABLE, f.b), f.score)
	if not b.mirrors.is_empty():
		_MarketAuctions.apply_batch_mirrors(_db, b)
	table_version += 1


## The rankings' change column (design/ux/rankings.md, user 2026-11-24: "change since last season"): every record keeps
## the rating and realm it had just before a season's results land ("prev", "prev_realm"), so the ranking read can
## rank the same list by last season's ratings. Snapped like base and offset (AC-PR-48: a reloaded game reads the same).
func snapshot_prev() -> void:
	for rec in _db.all(TABLE):
		rec["prev"] = _snap(float(rec.get("base", 0.0)) + float(rec.get("offset", 0.0)))
		rec["prev_realm"] = int(rec.get("realm", 0))
	table_version += 1


## Returns the ordered list of data file stems hashed into [method cast_asset_digest] for [param gd],
## including [constant CAST_DIAGRAM_ASSET_FILES] strictly when `crafting_diagrams.json:npc_use == true`
## (npc-builds.md Rule 12, AC-NB-24) and [constant CAST_MASTERY_ASSET_FILES] strictly when
## `dao_do_masteries.json:npc_use == true`.
static func cast_asset_files(gd: GameData) -> Array[String]:
	var out: Array[String] = []
	for fid in CAST_ASSET_FILES:
		out.append(str(fid))
	var npc_use: bool = gd != null and gd.registry != null and gd.registry.has_file(Diagrams.FILE) and bool(Diagrams.cfg(gd).get("npc_use", false))
	if npc_use:
		for dfid in CAST_DIAGRAM_ASSET_FILES:
			var ds: String = str(dfid)
			if not out.has(ds):
				out.append(ds)
	if DaoDoMastery.npc_use(gd):
		for mfid in CAST_MASTERY_ASSET_FILES:
			var ms: String = str(mfid)
			if not out.has(ms):
				out.append(ms)
	return out


## Deterministic 16-hex SHA-256 digest of the combat and build data files hashed into cast_ratings.json
## (Core Rule 16a; npc-builds.md Rule 12, AC-NB-24). Hashes [constant CAST_ASSET_FILES] (plus
## [constant CAST_DIAGRAM_ASSET_FILES] when `crafting_diagrams.json:npc_use == true`) and strictly the
## build-relevant subsections of `world_generation.json` (`npc_builds`, `archetypes`, `people.age_min_by_realm`).
## Never hashes combat backend choice (`FightBackend`) or `combat_rating_workers.json` knobs (ADR-0003 OQ1).
static func cast_asset_digest(gd: GameData) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for fid in cast_asset_files(gd):
		ctx.update((fid + "\n").to_utf8_buffer())
		var content: Dictionary = gd.file(fid) if (gd != null and gd.registry != null and gd.registry.has_file(fid)) else {}
		ctx.update(JSON.stringify(content, "", true).to_utf8_buffer())
		ctx.update("\n".to_utf8_buffer())
	if gd != null and gd.registry != null and gd.registry.has_file("world_generation"):
		var wg: Dictionary = gd.file("world_generation")
		var people_v: Variant = wg.get("people", {})
		var age_min: Variant = (people_v as Dictionary).get("age_min_by_realm", []) if people_v is Dictionary else []
		var wg_selective: Dictionary = _norm_dict({
			"archetypes": wg.get("archetypes", []),
			"npc_builds": wg.get("npc_builds", {}),
			"people": {
				"age_min_by_realm": age_min,
			},
		})
		ctx.update("world_generation:selective\n".to_utf8_buffer())
		ctx.update(JSON.stringify(wg_selective, "", true).to_utf8_buffer())
		ctx.update("\n".to_utf8_buffer())
	return ctx.finish().hex_encode().substr(0, 16)


## Loads offline precomputed full-panel base ratings for living authored cast and beasts (Core Rule 16a).
## Validates header schema, versions, and asset_digest, then each entry's realm and build_sig; any mismatch or
## missing file falls back silently to Rule 16 so stale ratings are never applied. Returns applied entry count.
func _apply_precomputed_cast() -> int:
	if not _gd.registry.has_file(CAST_RATINGS_FILE):
		return 0
	var pre: Dictionary = _gd.file(CAST_RATINGS_FILE)
	if int(pre.get("schema_version", 0)) != 1:
		return 0
	var data_ver: String = str(_knobs.get("data_version", ""))
	if str(pre.get("data_version", "")) != data_ver:
		return 0
	if _gd.registry.has_file(WorldBuilder.HISTORY_FILE):
		var hist: Dictionary = _gd.file(WorldBuilder.HISTORY_FILE)
		if int(pre.get("world_data_version", -1)) != int(hist.get("world_data_version", 0)):
			return 0
		if str(pre.get("world_history_version", "")) != str(hist.get("data_version", "")):
			return 0
	var want_digest: String = str(pre.get("asset_digest", ""))
	if want_digest == "" or want_digest != cast_asset_digest(_gd):
		return 0
	var entries_v: Variant = pre.get("entries", {})
	if not (entries_v is Dictionary) or (entries_v as Dictionary).is_empty():
		return 0
	var entries: Dictionary = entries_v as Dictionary
	var applied := 0
	for p: Dictionary in _db.living_raw():
		if not bool(p.get("alive", true)) or bool(p.get("is_player", false)):
			continue
		var ck: String = str(p.get("cast_key", ""))
		if ck == "" or not entries.has(ck):
			continue
		var e_v: Variant = entries[ck]
		if not (e_v is Dictionary):
			continue
		var e: Dictionary = e_v as Dictionary
		var realm: int = clampi(int(p.get("realm_index", 0)), 0, _max_realm())
		if int(e.get("realm", -1)) != realm:
			continue
		var sig: String = build_sig(p)
		if str(e.get("sig", "")) != sig:
			continue
		var rec: Dictionary = _db.get_record(TABLE, str(p.id))
		if rec.is_empty():
			rec = _ensure(str(p.id), realm, int(p.get("stage", 0)))
		rec["base"] = _snap(float(e.get("base", 0.0)))
		rec["offset"] = 0.0
		rec["n"] = 0
		rec["state"] = RATED
		rec["realm"] = realm
		rec["version"] = data_ver
		rec["sig"] = sig
		rec["panels"] = 1
		rec["seeds"] = {"season": -1, "counts": {}}
		_active_ids[str(p.id)] = true
		applied += 1
	if applied > 0:
		table_version += 1
	return applied


## World generation's ratings (rules 16 and 16a), outside any season budget: matching precomputed authored cast and
## beasts start Rated at zero load fights; the player takes a synchronous full panel; coarse panels then run for
## unrated NPCs of Kết Đan and above, then unrated NPCs at [param start_place], higher realm first then by id, until
## worldgen_fight_budget fights have run. Those NPCs start Stale; the rest stay Provisional. Seeds use season 0.
## Returns {player_fights, precomputed_cast, coarse_panels, fights}.
func worldgen(game_seed: int, player: Character, player_sheet: StatSheet, start_place: String) -> Dictionary:
	refresh()
	var out := {"player_fights": 0, "precomputed_cast": 0, "coarse_panels": 0, "fights": 0}
	out.precomputed_cast = _apply_precomputed_cast()
	if player != null:
		var done: Dictionary = run_panel(player, player_sheet, game_seed, 0)
		out.player_fights = int(done.get("fights", 0))
	var living: Array = _db.living_raw().filter(func(x):
		if not bool(x.get("alive", true)) or bool(x.get("is_player", false)):
			return false
		return str(_db.get_record(TABLE, str(x.id)).get("state", "")) != RATED)
	var by_realm := func(x, y):
		if int(x.realm_index) != int(y.realm_index):
			return int(x.realm_index) > int(y.realm_index)
		return id_less(str(x.id), str(y.id))
	var high: Array = living.filter(func(x): return int(x.realm_index) >= KD_REALM)
	high.sort_custom(by_realm)
	var local: Array = living.filter(func(x): return int(x.realm_index) < KD_REALM and str(x.get("location_id", "")) == start_place)
	local.sort_custom(by_realm)
	var b := SeasonBatch.new(self)
	b.game_seed = game_seed
	b.season = 0
	b.budget = int(_knobs.worldgen_fight_budget)
	b.panel_budget = b.budget
	for x in high + local:
		var p: RefCounted = _profile(x)
		if p != null:
			b.panels.append(_queue_panel(_db.get_record(TABLE, str(x.id)), p, true, build_sig(x), 0))
	if b.panels.is_empty():
		snapshot_prev()
		return out
	_prebuild(b)
	_hand_to_workers(b)
	b.run(true)
	apply_batch(b)
	out.coarse_panels = b.panels.filter(func(p): return not p.result.is_empty()).size()
	out.fights = b.panel_fights
	return out


## Rule 13's seed for the player's event fight against rated NPC [param npc_id]: a pair fight keyed on the game seed,
## the season and the sorted ids, plus its index among that pair's event fights this season (kept on the player's
## record), so no session draw is taken (ADR-0003 decision 4). The player is never in the batch's pairs, so these
## indexes never meet a batch fight's.
func event_fight_seed(player_id: String, npc_id: String, game_seed: int, season: int) -> int:
	var rec: Dictionary = _db.get_record(TABLE, player_id)
	var ev: Dictionary = rec.get("event_seeds", {})
	if int(ev.get("season", -1)) != season:
		ev = {"season": season, "counts": {}}
	var idx: int = int(ev.counts.get(npc_id, 0))
	ev.counts[npc_id] = idx + 1
	if not rec.is_empty():
		rec["event_seeds"] = ev
	var lo: String = player_id if id_less(player_id, npc_id) else npc_id
	var hi: String = npc_id if lo == player_id else player_id
	return RngUtils.stable_hash(SeasonBatch.PAIR_KEY % [game_seed, season, lo, hi, idx])


# --- Reading ratings ----------------------------------------------------------------------------------------------

## Formulas F, a world fight between person records [param a] and [param b] (rule 11): each side's rating lowered by
## its injury, the Elo chance moved by khí vận, clamped, and one draw from [param rng]. No fight runs and nothing
## stored changes. Returns {win (for a), chance, roll}.
func world_fight(a: Dictionary, b: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var duel: Dictionary = _gd.combat().duel
	var floor_v: float = float(duel.injured_power_floor)
	var he: float = float(_knobs.health_elo)
	var ra: Dictionary = peek_person(a)
	var rb: Dictionary = peek_person(b)
	var roll_a: float = float(ra.base) + float(ra.offset) + he * log(maxf(float(a.get("vitality", 1.0)), floor_v)) / log(10.0)
	var roll_b: float = float(rb.base) + float(rb.offset) + he * log(maxf(float(b.get("vitality", 1.0)), floor_v)) / log(10.0)
	var kv_a: float = float(a.get("thien_phu", {}).get("khi_van", 50))
	var kv_b: float = float(b.get("thien_phu", {}).get("khi_van", 50))
	var chance: float = clampf(PanelSearch.expected(roll_a, roll_b) + (kv_a - kv_b) * float(duel.khi_van_per_point),
		float(duel.min_win_chance), float(duel.max_win_chance))
	var roll: float = rng.randf()
	return {"win": roll < chance, "chance": chance, "roll": roll}


## Rule 9: the ranking of realms [param realms]' living rated NPCs plus [param player_id] when given: Rated and Stale
## by rating (ties: more rated fights, older, id), then Provisional ones the same way. Beasts and the dead are not
## listed. Each row: {id, rating, power, state, n}. Pure-peek via [method peek_person] (never writes to WorldDB).
func ranking(realms: Array, player_id: String = "") -> Array:
	var rows: Array = []
	for p: Dictionary in _db.living_raw():
		if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)):
			continue
		if not realms.has(int(p.get("realm_index", 0))):
			continue
		if bool(p.get("is_player", false)) and str(p.id) != player_id:
			continue
		var rec: Dictionary = peek_person(p)
		if str(rec.state) == GONE:
			continue
		var stored: Dictionary = _db.get_record(TABLE, str(p.id))
		var r: float = float(rec.base) + float(rec.offset)
		rows.append({"id": str(p.id), "rating": r, "power": ladder.power_number(r), "state": str(rec.state),
			"n": int(stored.get("n", 0)), "age": float(p.get("age", 0.0))})
	# Rule 9 (user decision 2026-11-24, "Mix by estimate"): one order by rating; a Provisional fighter stands where its
	# estimate puts it, marked, instead of after the Rated and Stale ones.
	rows.sort_custom(func(x, y):
		if x.rating != y.rating:
			return x.rating > y.rating
		if x.n != y.n:
			return x.n > y.n
		if x.age != y.age:
			return x.age > y.age
		return id_less(x.id, y.id))
	return rows


## Rule 13's id order: shorter ids first, then by text (so "p9" sorts before "p10").
static func id_less(a: String, b: String) -> bool:
	if a.length() != b.length():
		return a.length() < b.length()
	return a < b


func _panel_fight_bounds(start_k: int, warm: bool, coarse: bool) -> Array:
	var step: int = int(_knobs.warm_step) if warm else int(_knobs.cold_step)
	var fights: int = int(_knobs.coarse_probe_fights) if coarse else int(_knobs.probe_fights)
	var stop: int = int(_knobs.coarse_bracket) if coarse else 1
	var key := "%d:%d:%d:%d" % [start_k, step, stop, fights]
	if not _max_fights.has(key):
		var most := 0
		var least := 1 << 30
		var km: int = ladder.k_max
		var kmin: int = ladder.k_min
		for t in range(kmin - 1, km + 1):
			var count: Array = [0]
			var run := func(k: int) -> bool:
				count[0] += 1
				return k <= t
			PanelSearch.walk(run, km, start_k, step, stop, kmin)
			var c_val: int = int(count[0])
			if c_val > most:
				most = c_val
			if c_val < least:
				least = c_val
		_max_fights[key] = most * fights
		_min_fights[key] = maxi(fights, least * fights)
	return [int(_min_fights[key]), int(_max_fights[key])]


func _panel_min_fights(q: SeasonBatch.PanelJob) -> int:
	return int(_panel_fight_bounds(q.start_k, q.warm, q.coarse)[0])


func _queue_panel(rec: Dictionary, p: RefCounted, coarse: bool, sig: String, season_key: int) -> SeasonBatch.PanelJob:
	var q := SeasonBatch.PanelJob.new()
	var r: int = clampi(int(rec.realm), 0, _max_realm())
	q.id = str(rec.id)
	q.realm = r
	q.profile = p
	q.coarse = coarse
	q.warm = _is_warm(rec, r, coarse)
	q.start_k = ladder.nearest_rung(r, float(rec.base) + float(rec.offset)) if q.warm else 0
	q.sig = sig
	q.panels_before = int(rec.get("panels", 0))
	q.counts = (rec.seeds.counts as Dictionary).duplicate() if int(rec.seeds.season) == season_key else {}
	q.max_fights = int(_panel_fight_bounds(q.start_k, q.warm, coarse)[1])
	return q


func _is_warm(rec: Dictionary, r: int, coarse: bool) -> bool:
	return not coarse and str(rec.state) != PROVISIONAL and int(rec.get("realm", -1)) == r


func _set_base(rec: Dictionary, base: float, r: int, coarse: bool, sig: String) -> void:
	var had_base: bool = str(rec.state) != PROVISIONAL
	rec["base"] = _snap(base)
	if had_base or float(rec.offset) != 0.0:
		rec["offset"] = _snap(float(rec.offset) * float(_knobs.offset_keep))
		rec["n"] = floori(float(rec.n) * float(_knobs.offset_keep))
	rec["state"] = STALE if coarse else RATED
	rec["realm"] = r
	rec["version"] = str(_knobs.get("data_version", ""))
	rec["sig"] = sig
	rec["panels"] = int(rec.get("panels", 0)) + 1
	table_version += 1


func _combat_sheet(c: Character) -> StatSheet:
	if sheet_fn.is_valid():
		var obj: Object = sheet_fn.get_object()
		if obj is BuildGenerator and sheet_fn.get_method() == &"sheet_of":
			var bg: Variant = obj
			return StatSheet.build_combat(c, bg.game_data(), bg.world_db(), bg.dao_do_tree())
		return sheet_fn.call(c)
	return StatSheet.build_combat(c, _gd, _db, null)


func _compile_bf(build: Dictionary, errors: Array = []) -> RefCounted:
	if FightBackend.get_core() != null:
		return FightBackend.compile_build_file(_gd, build, errors)
	return FighterCompiler.from_build_file(build, _gd, [], errors)


## Fast compile-cache invalidation key for FighterCompiler inputs intentionally excluded from (or quantized in)
## [method build_sig] (exact Natal tenure `natal_seasons_eff`, traits, ties, sect halls, buffs, formations,
## side-tree ranks, sealing exhaustion, `tran_phap` level). Keeps `_compiled` bit-exact across save/load boundaries
## without altering [method build_sig] or `STALE` transitions.
func _compile_ephemeral_key(person: Dictionary) -> String:
	var nat_id: String = str(person.get("natal_item_id", ""))
	var nat_eff: int = BuildGenerator.natal_seasons_eff(person, Ties.now(_db)) if (nat_id != "" and _db != null) else 0
	var sid: String = str(person.get("sect_id", ""))
	var halls: Variant = _db.get_record("sects", sid).get("halls", null) if (sid != "" and _db != null) else null
	var tp_lv: int = 0
	var sk_v: Variant = person.get("skills", null)
	if sk_v is Dictionary:
		var tp_v: Variant = (sk_v as Dictionary).get("tran_phap", null)
		if tp_v is Dictionary:
			tp_lv = int((tp_v as Dictionary).get("level", 0))
		elif tp_v is int or tp_v is float:
			tp_lv = int(tp_v)
	var parts: Array = [
		nat_eff,
		sid,
		int(person.get("sealing_exhaustion_seasons", 0)),
		bool(person.get("has_edge", false)),
		tp_lv,
	]
	for k in ["npc_traits", "tie_rows", "tribulation_buffs", "quest_boons", "interaction_buffs", "formations", "side_tree_ranks"]:
		var v: Variant = person.get(k, null)
		if v is Dictionary and not (v as Dictionary).is_empty():
			parts.append([k, _norm_dict(v as Dictionary)])
		elif v is Array and not (v as Array).is_empty():
			parts.append([k, _norm_array(v as Array)])
	if halls is Dictionary and not (halls as Dictionary).is_empty():
		parts.append(["halls", _norm_dict(halls as Dictionary)])
	return str(_stable_hash(JSON.stringify(parts, "", true)))


## An NPC's compiled fighter ([code]NativeProfile[/code] when native is loaded, else [FighterProfile]), cached while
## its build signature and ephemeral compile inputs hold; null (logged) when the compiler refuses it.
func _profile(person: Dictionary) -> RefCounted:
	var id: String = str(person.id)
	var sig: String = build_sig(person)
	var eph: String = _compile_ephemeral_key(person)
	var hit: Dictionary = _compiled.get(id, {})
	if not hit.is_empty() and str(hit.sig) == sig and str(hit.get("eph", "")) == eph:
		return hit.profile
	var c := Character.from_dict(person)
	var errors: Array = []
	var sh: StatSheet = _combat_sheet(c)
	var build: Dictionary = FighterCompiler.character_build_file(c, _gd, _db, sh, [], {"for_ranking": true})
	var pay: Dictionary = Diagrams.panel_payload(_gd, c, sh)
	if not pay.is_empty():
		build["diagram"] = pay   # the worker processes apply it too (FightBackend.compile_build_file)
	var p: RefCounted = _compile_bf(build, errors)
	if p == null:
		log_lines.append("cannot compile %s: %s" % [id, "; ".join(errors.map(func(e): return str(e)))])
		_compiled.erase(id)
		return null
	_compiled[id] = {"sig": sig, "eph": eph, "profile": p, "build": build}
	return p


## The worker pool for batches (ADR-0003 decision 13), from combat_rating_workers.json; null runs on threads.
func worker_pool() -> RatingWorkerPool:
	if not _pool_checked:
		_pool_checked = true
		var w: Dictionary = _gd.file(WORKERS_FILE) if _gd.registry.has_file(WORKERS_FILE) else {}
		var n: int = RatingWorkerPool.worker_count(int(w.get("rating_workers", 0)), int(w.get("rating_workers_max", 12)))
		if n > 0 and RatingWorkerPool.supported():
			_pool = RatingWorkerPool.new(_gd, n, float(w.get("rating_worker_timeout", 120.0)))
	return _pool


## Gives [param b] the worker pool and the build files of every fighter it fights with.
func _hand_to_workers(b: SeasonBatch, player_build: Dictionary = {}, player_id: String = "") -> void:
	var template: RatingWorkerPool = worker_pool()
	if template == null:
		return
	b.pool = template.for_batch()   # its own pool: two batches can be in flight (rule 13, one season late)
	for p in b.panels:
		if p.id == player_id and not player_build.is_empty():
			b.builds[p.id] = player_build
		elif _compiled.has(p.id):
			b.builds[p.id] = _compiled[p.id].build
	for f in b.pairs:
		b.builds[f.a] = _compiled[f.a].build
		b.builds[f.b] = _compiled[f.b].build


## Prebuilds ladder rungs (once a session): when native [code]NativeLadder[/code] is available, packs only the
## 5 realm-typical [code]k = 0[/code] profiles into C++ instead of building all 2,565 GDScript [FighterProfile]s
## upfront (individual rungs still load lazily on demand via [method RatingLadder.rung_profile]). Falls back to
## full GDScript prebuild when native packing is unavailable.
func _prebuild(_b: SeasonBatch) -> void:
	if _prebuilt:
		return
	if FightBackend.is_native_available() and ladder.is_ready_for_native():
		var core: Object = FightBackend.get_core()
		var nk: RefCounted = NativeFightPack.pack_constants_cached(core, _k) if core != null else null
		if nk != null and NativeFightPack.pack_ladder_cached(core, nk, _k, ladder) != null:
			_prebuilt = true
			return
	for r in ladder.anchors.size():
		ladder.prebuild(r)
	_prebuilt = true


func _add_pair(b: SeasonBatch, x: String, y: String, kind: String, met: Dictionary) -> void:
	var f := SeasonBatch.PairFight.new()
	f.a = x if id_less(x, y) else y
	f.b = y if f.a == x else x
	var key: String = f.a + "|" + f.b
	f.index = int(met.get(key, 0))
	met[key] = f.index + 1
	f.kind = kind
	f.seed = _stable_hash(SeasonBatch.PAIR_KEY % [b.game_seed, b.season, f.a, f.b, f.index])
	b.pairs.append(f)


## Rule 7 and its Edge Cases for realm [param r]'s NPCs [param people].
func _matchmake(b: SeasonBatch, people: Array, r: int, met: Dictionary) -> void:
	var rounds: int = int((_knobs.match_fights as Array)[r]) if r < (_knobs.match_fights as Array).size() else 0
	var n: int = people.size()
	if rounds <= 0 or n < 2:
		return
	var order: Array[String] = []
	order.resize(n)
	var rating := {}
	for i in n:
		var id: String = str((people[i] as Dictionary).id)
		order[i] = id
		rating[id] = rating_of(id)
	order.sort_custom(func(x: String, y: String) -> bool:
		var rx: float = float(rating[x])
		var ry: float = float(rating[y])
		if rx != ry:
			return rx > ry
		return id_less(x, y))
	var w: int = int(_knobs.match_window)
	var matched_adj := {}   # id -> {opponent_id: true} for pairs met in this season's matchmaking
	var empty_dict := {}
	for round in rounds:
		var rng := RandomNumberGenerator.new()
		rng.seed = _stable_hash(MATCH_KEY % [b.game_seed, b.season, r, round])
		var used := {}
		for i in n:
			var me: String = order[i]
			if used.has(me):
				continue
			var me_m: Dictionary = matched_adj.get(me, empty_dict)
			var cands: Array = _candidates_adj(order, i, w, used, me_m)
			if cands.is_empty():
				cands = _candidates_adj(order, i, 2 * w, used, me_m)
			if cands.is_empty():
				continue
			if b.pairs.size() >= b.budget:
				return
			var other: String = cands[rng.randi_range(0, cands.size() - 1)]
			used[me] = true
			used[other] = true
			if not matched_adj.has(me):
				matched_adj[me] = {}
			(matched_adj[me] as Dictionary)[other] = true
			if not matched_adj.has(other):
				matched_adj[other] = {}
			(matched_adj[other] as Dictionary)[me] = true
			_add_pair(b, me, other, "match", met)


static func _candidates_adj(order: Array[String], i: int, w: int, used: Dictionary, me_matched: Dictionary) -> Array:
	var out: Array = []
	var lo: int = maxi(0, i - w)
	var hi: int = mini(order.size(), i + w + 1)
	for j in range(lo, hi):
		if j == i:
			continue
		var o: String = order[j]
		if used.has(o) or me_matched.has(o):
			continue
		out.append(o)
	return out


## Test-only candidate filter retained for `rating_season_batch_test.gd` parity assertions.
func _candidates(order: Array, i: int, w: int, used: Dictionary, matched: Dictionary) -> Array:
	var me: String = order[i]
	var out: Array = []
	for j in range(maxi(0, i - w), mini(order.size(), i + w + 1)):
		var o: String = order[j]
		if j == i or used.has(o):
			continue
		var key: String = (me + "|" + o) if id_less(me, o) else (o + "|" + me)
		if matched.has(key):
			continue
		out.append(o)
	return out


## Rule 8's Kết Đan round robin: at the year's first planning its rated Kết Đan NPCs are listed and their pairs dealt
## evenly across the year's seasons (pair t to season t mod seasons); each season plays its slice in a keyed-shuffle
## order. A pair whose fighter has died or left the realm since is dropped; undealt pairs end with the year.
func _kd_slice(b: SeasonBatch, fighters: Array, year: int, season_in_year: int, met: Dictionary) -> void:
	var st: Dictionary = _db.get_record(TABLE, SEASON_RECORD)
	if st.is_empty() or int(st.get("kd_year", -1)) != year:
		var ids: Array = fighters.filter(func(x): return int(x.realm_index) == KD_REALM).map(func(x): return str(x.id))
		ids.sort_custom(id_less)
		st = {"id": SEASON_RECORD, "kd_year": year, "kd_ids": ids}
		_db.put(TABLE, st)
	if b.pairs.size() >= b.budget:
		return   # the year's deal is recorded above; this season's slice could not play
	var here := {}
	for x in fighters:
		if int(x.realm_index) == KD_REALM:
			here[str(x.id)] = true
	var ids2: Array = st.kd_ids
	var spy: int = int(_gd.cultivation_rules().seasons_per_year)
	var slice: Array = []
	var t := 0
	for i in ids2.size():
		for j in range(i + 1, ids2.size()):
			if t % spy == season_in_year and here.has(ids2[i]) and here.has(ids2[j]):
				slice.append([ids2[i], ids2[j]])
			t += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash(KD_KEY % [b.game_seed, year, season_in_year])
	for pr in RngUtils.shuffled(rng, slice):
		if b.pairs.size() >= b.budget:
			break
		_add_pair(b, pr[0], pr[1], "kd", met)


func _alive(id: String) -> bool:
	return bool(_db.peek_record("people", id).get("alive", false))


static func _snap(x: float) -> float:
	return snappedf(x, 0.1)
