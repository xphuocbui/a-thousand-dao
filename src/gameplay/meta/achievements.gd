class_name Achievements
extends RefCounted
## Thành Tựu (Achievements): strictly badge-only cross-life milestone rules over
## `assets/data/meta_achievements.json` (zero stats, items, Đạo Đồ points, or Karma).
## Pure eligibility and condition evaluation live here (`ADR-0002` zero RNG draws);
## profile-wide atomic persistence lives in [AchievementStore].
## Spec: `design/gdd/achievements.md` (Rules 1–7, Formulas F1–F3).
##
## Usage:
## [codeblock]
## var book := Achievements.new(gd, AchievementStore.new("user://achievements.json"))
## for a in book.check(session):          # newly earned this call
##     print("%s — %s" % [a.name, a.desc])
## [/codeblock]

const DEFAULT_CATEGORIES: Array = [
	{"id": "realms_roots", "name": "Realms & Roots (Cảnh Giới & Linh Căn)"},
	{"id": "crafts_abode", "name": "Crafts & Cave Abode (Đạo Nghệ & Động Phủ)"},
	{"id": "combat_rankings", "name": "Combat, Tribulation & Power Rankings (Chiến Đấu, Thiên Kiếp & Bảng Xếp Hạng)"},
	{"id": "world_ties", "name": "World, Sects, Quests & Ties (Thế Giới, Tông Môn, Nhiệm Vụ & Nhân Duyên)"},
	{"id": "dao_do_builds", "name": "Đạo Đồ & Builds (Đạo Đồ & Kết Cấu)"},
	{"id": "one_life_prestige", "name": "One Life Prestige (Nhất Sinh Vinh Dự)"},
]

var _gd: GameData
var store: AchievementStore


func _init(gd: GameData, achievement_store: AchievementStore) -> void:
	_gd = gd
	store = achievement_store


## Every achievement definition from `meta_achievements.json`.
func all() -> Array:
	if _gd == null:
		return []
	return _gd.file("meta_achievements").get("achievements", [])


## Ordered achievement categories from `meta_achievements.json`, falling back to the
## 6 canonical categories when omitted in minimal unit fixtures.
func categories() -> Array:
	if _gd != null:
		var cats: Variant = _gd.file("meta_achievements").get("categories", [])
		if cats is Array and not (cats as Array).is_empty():
			return cats as Array
	return DEFAULT_CATEGORIES.duplicate(true)


## True when this life can earn achievements (Fated / Thiên Định birth; Rule 2).
static func enabled_for(c: Character) -> bool:
	return c != null and c.birth_mode == "thien_dinh"


## Formula F1 (`E_trib`): true when [param a] does not require Heavenly Tribulation or
## [param s] has `tribulation_enabled == true` (Rule 4, Q2a).
static func tribulation_eligible(s: GameSession, a: Dictionary) -> bool:
	if not bool(a.get("requires_tribulation", false)):
		return true
	if s == null:
		return false
	return bool(_prop(s, "tribulation_enabled", true))


## Formula F1 (`E_one_life`): true when [param s] is eligible for `one_life` prestige badges
## (Rule 3, `AC-CK-21`, `AC-B02`): requires `playthrough_mode == "one_life"`,
## `death_reloaded == false`, and a non-empty `playthrough_id`.
## Optional overrides allow isolated testing.
static func one_life_eligible(s: GameSession, mode_override: String = "", death_reloaded_override: Variant = null) -> bool:
	if s == null:
		return false
	var mode: String = mode_override if mode_override != "" else _playthrough_mode(s)
	var reloaded: bool = false
	if death_reloaded_override != null:
		reloaded = bool(death_reloaded_override)
	elif s.has_meta("death_reloaded"):
		reloaded = bool(s.get_meta("death_reloaded"))
	else:
		var raw_reloaded: Variant = s.get("death_reloaded")
		if raw_reloaded != null:
			reloaded = bool(raw_reloaded)
	var pt_id: String = ""
	if s.has_meta("playthrough_id"):
		pt_id = str(s.get_meta("playthrough_id"))
	else:
		var raw_pt: Variant = s.get("playthrough_id")
		if raw_pt != null:
			pt_id = str(raw_pt)
	return mode == "one_life" and not reloaded and pt_id != ""


## Rule 11 (`AC-CK-21`): returns true when loading a One Life save whose [param playthrough_id]
## already has a Lives death entry in [param codex_store], requiring the save to be marked
## `death_reloaded`.
static func should_mark_death_reloaded(playthrough_mode: String, playthrough_id: String, codex_store: CodexStore) -> bool:
	if playthrough_mode != "one_life" or playthrough_id == "" or codex_store == null:
		return false
	return codex_store.has_life_for_playthrough(playthrough_id)


## Evaluates every unearned achievement against [param s], updates cross-life
## `store.meta.hoa_than_root_tiers` (Rule 7) before the badge loop, records newly earned
## badges, and saves whenever `not fresh.is_empty() or meta_changed`. Consumes 0 RNG draws.
func check(s: GameSession, playthrough_mode: String = "", death_reloaded: Variant = null) -> Array:
	if s == null or s.player == null or store == null or not enabled_for(s.player) or s.cheated:
		return []
	var meta_changed: bool = _record_hoa_than_root_tier(s)
	var can_one_life: bool = one_life_eligible(s, playthrough_mode, death_reloaded)
	var fresh: Array = []
	for raw_a in all():
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a
		if bool(a.get("one_life", false)) and not can_one_life:
			continue
		if not tribulation_eligible(s, a):
			continue
		var aid: String = str(a.get("id", ""))
		if aid == "" or store.has(aid):
			continue
		var cond: Variant = a.get("condition", {})
		if cond is Dictionary and met(s, cond as Dictionary):
			store.earn(aid, {"life": s.player.name, "year": s.year, "age": int(s.player.age)})
			fresh.append(a)
	if not fresh.is_empty() or meta_changed:
		store.save()
	return fresh


## Formula F3: strictly pure evaluator for all 13 condition types (mutates 0 fields on
## `WorldDB`, `Character`, `AchievementStore`, or `rng`). Unknown types or unknown realm IDs
## fail closed (`false`).
func met(s: GameSession, cond: Dictionary) -> bool:
	if s == null or s.player == null or cond.is_empty():
		return false
	var c: Character = s.player
	match str(cond.get("type", "")):
		"realm":
			var target: int = _gd.realm_index(str(cond.get("realm", ""))) if _gd != null else -1
			if target < 0:
				return false
			if not _h_realm(s, c, target):
				return false
			if cond.has("max_age") and age_bt(s, c, target) > float(cond["max_age"]):
				return false
			if cond.has("min_elements") and (c.linh_can == null or c.linh_can.base_count() < int(cond["min_elements"])):
				return false
			if cond.has("sectless_life") and bool(cond["sectless_life"]):
				if c.sect_id != "" or bool(_prop(c, "ever_joined_sect", false)):
					return false
			if cond.has("origin") and c.origin != str(cond["origin"]):
				return false
			return true
		"skill":
			var skill_id: String = str(cond.get("skill", ""))
			if skill_id == "":
				return false
			return _h_up(s, c, "skill:" + skill_id, float(c.skill_level(skill_id)), float(int(cond.get("level", 0))))
		"formation":
			var lv_max: int = 0
			for lv in c.formations.values():
				lv_max = maxi(lv_max, int(lv))
			for diag in c.known_diagrams:
				if diag is Dictionary:
					lv_max = maxi(lv_max, int((diag as Dictionary).get("level", 0)))
			return _h_up(s, c, "max_formation_level", float(lv_max), float(int(cond.get("level", 0))))
		"beasts":
			return _h_up(s, c, "beasts", float(c.beasts.size()), float(int(cond.get("count", 0))))
		"insect_colonies":
			return _h_up(s, c, "insect_colonies", float(_colony_count(s, c)), float(int(cond.get("count", 0))))
		"bien_di":
			var vcount: int = c.linh_can.variants.size() if c.linh_can != null else 0
			return _h_up(s, c, "variants", float(vcount), float(int(cond.get("count", 0))))
		"age":
			return _h_up(s, c, "age", float(c.age), float(cond.get("age", 0.0)))
		"milestone", "event":
			var mid: String = str(cond.get("milestone", cond.get("event", "")))
			if mid == "":
				return false
			if _h_mile(c, mid):
				return true
			if not bool(_prop(s, "is_heir_life", false)) and _legacy_event_logged(s, c, mid):
				return true
			return false
		"dao_do":
			if s.tree == null:
				return false
			var has_clause: bool = false
			if cond.has("keystones"):
				has_clause = true
				if not _h_up(s, c, "dao_do_keystones", float(_open_keystone_count(s, c)), float(int(cond["keystones"]))):
					return false
			if cond.has("nodes"):
				has_clause = true
				if not _h_up(s, c, "dao_do_nodes", float(c.tree_nodes.size()), float(int(cond["nodes"]))):
					return false
			return has_clause
		"abode_grade":
			return _h_up(s, c, "abode_grade", float(_owned_abode_grade(s, c)), float(int(cond.get("grade", 0))))
		"ranking":
			if str(cond.get("list", "")) != "van_dinh":
				return false
			var rk: int = _van_dinh_rank(s, c)
			return _h_rank(s, c, "van_dinh_rank", rk, int(cond.get("max_rank", 0)))
		"continue_generation":
			if _playthrough_mode(s) != "continue":
				return false
			var fated_gen: int = int(_prop(s, "fated_continue_generation", 0))
			return fated_gen >= int(cond.get("min_gen", 0))
		"root_tier_mastery":
			if store == null:
				return false
			if cond.has("realm") and _gd != null and _gd.realm_index(str(cond["realm"])) < 0:
				return false
			var req_raw: Variant = cond.get("tiers", [])
			if not (req_raw is Array) or (req_raw as Array).is_empty():
				return false
			var recorded_raw: Variant = store.meta.get("hoa_than_root_tiers", [])
			if not (recorded_raw is Array):
				return false
			var have: Dictionary = {}
			for t in (recorded_raw as Array):
				have[int(t)] = true
			for req_t in (req_raw as Array):
				if not have.has(int(req_t)):
					return false
			return true
	return false


## Formula F2 (`age_bt`): exact age at which [param c] entered realm [param r].
## Returns `0.0` for `r <= 0`; reads `c.breakthrough_ages[r]` when present (immune to
## season ticks, Cap #23 age burn, and S11 pruning); falls back on legacy saves to
## season-aware `player_breakthrough` event arithmetic rejecting future timestamps (`+INF`).
func age_bt(s: GameSession, c: Character, r: int) -> float:
	if r <= 0:
		return 0.0
	if c == null:
		return INF
	var bt_ages: Variant = _prop(c, "breakthrough_ages", {})
	if bt_ages is Dictionary:
		var bt_dict: Dictionary = bt_ages
		if bt_dict.has(r):
			return float(bt_dict[r])
		var r_key: String = str(r)
		if bt_dict.has(r_key):
			return float(bt_dict[r_key])
	if s == null:
		return maxf(0.0, c.age) if c.realm_index >= r else INF
	var realm_name: String = str(_gd.realm(r).get("name", "")) if _gd != null else ""
	var spy: int = maxi(1, int(_gd.cultivation_rules().get("seasons_per_year", 4))) if _gd != null else 4
	if s.db != null and realm_name != "":
		for e in s.db.events_of(c.id):
			if not (e is Dictionary):
				continue
			var ev: Dictionary = e
			if str(ev.get("type", "")) == "player_breakthrough" and str(ev.get("data", {}).get("refs", {}).get("realm", "")) == realm_name:
				var ey: int = int(ev.get("year", 0))
				var es: int = int(ev.get("season", 0))
				if ey > s.year or (ey == s.year and es > s.season):
					return INF
				var elapsed: float = float(s.year - ey) + float(s.season - es) / float(spy)
				return maxf(0.0, c.age - elapsed)
	if not bool(_prop(s, "is_heir_life", false)) and c.realm_index >= r:
		return maxf(0.0, c.age)
	return INF


func _age_bt(s: GameSession, c: Character, r: int) -> float:
	return age_bt(s, c, r)


func _record_hoa_than_root_tier(s: GameSession) -> bool:
	if _gd == null or store == null or s == null or s.player == null:
		return false
	var hoa_than_idx: int = _gd.realm_index("hoa_than")
	if hoa_than_idx < 0 or not _h_realm(s, s.player, hoa_than_idx):
		return false
	var c: Character = s.player
	var tier: int = int(_prop(c, "hoa_than_root_tier", 0))
	if tier == 0 and c.linh_can != null:
		tier = clampi(c.linh_can.base_count(), 1, 5)
		_set_prop(c, "hoa_than_root_tier", tier)
	if tier < 1 or tier > 5:
		return false
	var raw_tiers: Variant = store.meta.get("hoa_than_root_tiers", [])
	var tiers: Array[int] = []
	if raw_tiers is Array:
		for t in (raw_tiers as Array):
			var ti: int = int(t)
			if ti >= 1 and ti <= 5 and not tiers.has(ti):
				tiers.append(ti)
	if tiers.has(tier):
		return false
	tiers.append(tier)
	tiers.sort()
	store.meta["hoa_than_root_tiers"] = tiers
	return true


func _h_realm(s: GameSession, c: Character, target: int) -> bool:
	if c == null or target < 0 or c.realm_index < target:
		return false
	if not bool(_prop(s, "is_heir_life", false)):
		return true
	if target > int(_prop(s, "start_realm_this_life", 0)):
		return true
	return _has_breakthrough_age(c, target)


func _h_up(s: GameSession, c: Character, key: String, val: float, req: float) -> bool:
	if val < req:
		return false
	if not bool(_prop(s, "is_heir_life", false)):
		return true
	var baselines: Dictionary = _heir_baselines(s)
	if float(baselines.get(key, 0.0)) < req:
		return true
	return _h_mile(c, key)


func _h_rank(s: GameSession, c: Character, key: String, rank: int, max_rank: int) -> bool:
	if rank < 1 or rank > max_rank:
		return false
	if not bool(_prop(s, "is_heir_life", false)):
		return true
	var baselines: Dictionary = _heir_baselines(s)
	var base_rank: int = int(baselines.get(key, 0))
	if base_rank == 0 or base_rank > max_rank:
		return true
	return _h_mile(c, key)


func _h_mile(c: Character, milestone_id: String) -> bool:
	if c == null or milestone_id == "":
		return false
	var miles: Variant = _prop(c, "player_milestones", {})
	return miles is Dictionary and bool((miles as Dictionary).get(milestone_id, false))


func _legacy_event_logged(s: GameSession, c: Character, event_type: String) -> bool:
	if s == null or s.db == null or c == null or event_type == "":
		return false
	for e in s.db.events_of(c.id):
		if e is Dictionary and str((e as Dictionary).get("type", "")) == event_type:
			return true
	return false


func _owned_abode_grade(s: GameSession, c: Character) -> int:
	if s == null or s.db == null or c == null or c.home_id == "":
		return 0
	var home: Dictionary = s.db.get_record("places", c.home_id)
	if home.is_empty():
		return 0
	var qi: Variant = home.get("qi", {})
	if not (qi is Dictionary):
		return 0
	var rec: Dictionary = CaveAbode.home_rec(qi as Dictionary, c.id)
	if not CaveAbode.is_abode(rec):
		return 0
	return CaveAbode.grade_of(rec)


func _open_keystone_count(s: GameSession, c: Character) -> int:
	if s == null or s.tree == null or c == null:
		return 0
	var count: int = 0
	var seen: Dictionary = {}
	for raw_id in c.tree_nodes:
		var nid: int = int(raw_id)
		if seen.has(nid):
			continue
		seen[nid] = true
		var nd: Dictionary = s.tree.node(nid)
		if str(nd.get("kind", "")) == "keystone":
			count += 1
	return count


func _van_dinh_rank(s: GameSession, c: Character) -> int:
	if s == null or c == null or s.db == null or s.ratings == null or not s.ratings_on():
		return 0
	var gd: GameData = _gd if _gd != null else s.gd
	var top_r: Array = RatingService.top_realms(gd)
	if not c.alive or c.is_beast or not top_r.has(c.realm_index):
		return 0
	var me_dict: Dictionary = c.to_dict()
	var me_peek: Dictionary = s.ratings.peek_person(me_dict)
	if str(me_peek.get("state", "")) != RatingService.RATED:
		return 0
	var my_stored: Dictionary = s.db.get_record(RatingService.TABLE, c.id)
	var my_rating: float = float(me_peek.get("base", 0.0)) + float(me_peek.get("offset", 0.0))
	var my_n: int = int(my_stored.get("n", 0))
	var my_age: float = float(c.age)
	var my_id: String = c.id
	var rank: int = 1
	for raw_p in s.db.living():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p
		if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)):
			continue
		var pid: String = str(p.get("id", ""))
		if pid == my_id or bool(p.get("is_player", false)):
			continue
		if not top_r.has(int(p.get("realm_index", 0))):
			continue
		var rec: Dictionary = s.ratings.peek_person(p)
		if str(rec.get("state", "")) == RatingService.GONE:
			continue
		var other_rating: float = float(rec.get("base", 0.0)) + float(rec.get("offset", 0.0))
		var other_stored: Dictionary = s.db.get_record(RatingService.TABLE, pid)
		var other_n: int = int(other_stored.get("n", 0))
		var other_age: float = float(p.get("age", 0.0))
		var beats_me: bool = false
		if other_rating != my_rating:
			beats_me = other_rating > my_rating
		elif other_n != my_n:
			beats_me = other_n > my_n
		elif other_age != my_age:
			beats_me = other_age > my_age
		else:
			beats_me = RatingService.id_less(pid, my_id)
		if beats_me:
			rank += 1
	return rank


func _colony_count(_s: GameSession, c: Character) -> int:
	if c == null:
		return 0
	var cols: Variant = _prop(c, "insect_colonies", [])
	if cols is Array:
		return (cols as Array).size()
	if cols is Dictionary:
		return (cols as Dictionary).size()
	if typeof(cols) in [TYPE_INT, TYPE_FLOAT]:
		return maxi(0, int(cols))
	return 0


func _has_breakthrough_age(c: Character, realm_idx: int) -> bool:
	var bt_ages: Variant = _prop(c, "breakthrough_ages", {})
	if not (bt_ages is Dictionary):
		return false
	var bt_dict: Dictionary = bt_ages
	return bt_dict.has(realm_idx) or bt_dict.has(str(realm_idx))


func _heir_baselines(s: GameSession) -> Dictionary:
	var raw: Variant = _prop(s, "heir_baselines", {})
	return raw as Dictionary if raw is Dictionary else {}


static func _playthrough_mode(s: GameSession) -> String:
	if s == null:
		return ""
	if s.has_meta("playthrough_mode"):
		var meta_mode: String = str(s.get_meta("playthrough_mode"))
		if meta_mode != "":
			return meta_mode
	var raw_mode: Variant = s.get("playthrough_mode")
	if raw_mode != null and str(raw_mode) != "":
		return str(raw_mode)
	return "one_life"


static func _prop(obj: Object, key: String, fallback: Variant) -> Variant:
	if obj == null:
		return fallback
	if key in obj:
		var val: Variant = obj.get(key)
		return val if val != null else fallback
	if obj.has_meta(key):
		var mval: Variant = obj.get_meta(key)
		return mval if mval != null else fallback
	return fallback


static func _set_prop(obj: Object, key: String, val: Variant) -> void:
	if obj == null:
		return
	if key in obj:
		obj.set(key, val)
	else:
		obj.set_meta(key, val)
