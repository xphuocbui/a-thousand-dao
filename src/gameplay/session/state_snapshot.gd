class_name StateSnapshot
extends RefCounted
## Captures the player-facing numbers of a [GameSession] so a frontend can show what an
## action changed ("Tu vi 14 → 28 · Linh thạch 44 → 39 · gained Trúc Cơ Đan").
## A handful of fields plus the player's item names. With Power Rankings on, the power is the power number, and
## reading it is pure-peek (via [method RatingService.peek_person]) and never runs panels or mutates WorldDB.
##
## Usage:
## [codeblock]
## var before: Dictionary = StateSnapshot.take(session)
## session.cultivate(4)
## for ch in StateSnapshot.diff(before, StateSnapshot.take(session), session.gd):
##     print(ch.text)
## [/codeblock]

const _InsectColonyKeeper := preload("res://src/gameplay/character/insect_colony_keeper.gd")
const AGE_BURN_EPSILON: float = 0.05
const _SKILL_FALLBACK_LABELS := {
	"dan_dao": "Way of Alchemy (Đan Đạo)",
	"luyen_khi": "Artifact Refining (Luyện Khí)",
	"luyen_bao": "Artifact Refining (Luyện Bảo)",
	"tran_phap": "Formations (Trận Pháp)",
	"phu_luc": "Talismans (Phù Lục)",
	"ngu_thu": "Beast Taming (Ngự Thú)",
}


## Resolves the display label for a craft skill key from `character_stat_labels.json` (with human-readable fallback),
## never returning raw snake_case identifiers like `"dan_dao"` (guidance-layer.md Rule 9, AC-GL-21).
static func skill_label(gd: GameData, skill_key: String) -> String:
	if gd != null and gd.registry != null and gd.registry.has_file("character_stat_labels"):
		var sl_file: Dictionary = gd.file("character_stat_labels")
		for sec in ["skill_labels", "labels"]:
			var tbl: Variant = sl_file.get(sec, null)
			if tbl is Dictionary and (tbl as Dictionary).has(skill_key):
				var entry: Variant = (tbl as Dictionary)[skill_key]
				if entry is Dictionary and str((entry as Dictionary).get("name", "")) != "":
					return str((entry as Dictionary).get("name", ""))
				if sec == "skill_labels" and entry is String and str(entry) != "":
					return str(entry)
	return (
		str(_SKILL_FALLBACK_LABELS[skill_key])
		if _SKILL_FALLBACK_LABELS.has(skill_key)
		else skill_key.replace("_", " ").capitalize()
	)


static func _is_observer_session(s: GameSession) -> bool:
	if s == null:
		return false
	if s.has_method("is_observer_mode"):
		return bool(s.call("is_observer_mode"))
	var raw_mode: Variant = s.get("session_mode")
	if raw_mode is String:
		var mode_s: String = str(raw_mode)
		if mode_s in ["POST_DEATH_OBSERVER", "OBSERVER_READONLY", "OBSERVER_GOD"]:
			return true
	return str(s.playthrough_status) == "observer"


static func _is_sandbox_session(s: GameSession) -> bool:
	if s == null:
		return false
	if s.has_method("is_sandbox_mode"):
		return bool(s.call("is_sandbox_mode"))
	var raw_latch: Variant = s.get("sandbox_latched")
	if raw_latch is bool:
		return bool(raw_latch)
	return false


static func _session_mode_of(s: GameSession) -> String:
	if s == null:
		return "MORTAL_PLAY"
	if s.has_method("get_session_mode"):
		var m: String = str(s.call("get_session_mode"))
		if m != "":
			return m
	var raw_mode: Variant = s.get("session_mode")
	if raw_mode is String and str(raw_mode) != "":
		return str(raw_mode)
	if str(s.playthrough_status) == "observer":
		return "OBSERVER_GOD" if _is_sandbox_session(s) else "OBSERVER_READONLY"
	return "MORTAL_PLAY"


## Read-only HUD / window guard and v2 companion summary snapshot (design/ux/beasts-window.md §8, ADR-0006, ADR-0017).
## Pure-peek: never mutates [param s], `WorldDB`, `Character`, or `rng`.
## Branches cleanly for detached Observer Mode (`s.player == null` and `is_observer_mode()`) preserving
## `playthrough_status` (`"observer"`) and `life_over = false`, and returns fail-closed defaults if no life is active.
static func of(s: GameSession) -> Dictionary:
	if s != null and s.player == null and _is_observer_session(s):
		var obs_status: String = str(s.playthrough_status)
		if obs_status == "":
			obs_status = "observer"
		var obs_out: Dictionary = _build_of(
			true, false, 0.0, obs_status, false, 0, 0, 0, 0, 0, 0, 0, false, false, false, false, false
		)
		obs_out["observer_mode"] = true
		obs_out["session_mode"] = _session_mode_of(s)
		obs_out["sandbox_mode"] = _is_sandbox_session(s)
		return obs_out.duplicate(true)
	if s == null or s.player == null or s.gd == null or s.db == null:
		var empty_out: Dictionary = _build_of(
			true, false, 0.0, KarmicRules.STATUS_ENDED, true, 0, 0, 0, 0, 0, 0, 0, false, false, false, false, false
		)
		empty_out["observer_mode"] = false
		empty_out["session_mode"] = _session_mode_of(s)
		empty_out["sandbox_mode"] = _is_sandbox_session(s)
		return empty_out.duplicate(true)
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var event_wait: bool = s.has_pending_event() or s.has_pending_mercy()
	var is_over: bool = bool(s.life_over or not c.alive)
	var status: String = str(s.playthrough_status)
	var look_only: bool = event_wait or is_over or status != KarmicRules.STATUS_ACTIVE
	var fshare: float = InteractionRules.focus_yield_share(s.season_time_used)

	var bk: BeastKeeper = s.beasts if s.beasts != null else BeastKeeper.new(gd, db)
	var ck: _InsectColonyKeeper = s.colonies if s.colonies != null else _InsectColonyKeeper.new(gd, db)
	var living_beasts: Array = bk.owned(c)
	var colony_count: int = c.insect_colonies.size()
	var active_beast_count: int = 0
	var deployed_colony_count: int = 0
	var beast_feed_lt: int = 0
	var colony_feed_lt: int = 0
	var colony_diet_value: int = 0
	var any_injured: bool = false
	var any_disobedient: bool = false
	var any_unfed_risk: bool = false
	var has_natal: bool = false

	# Simulate remaining purse in exact Step 13b payment order (Natal -> other beasts -> colonies) without mutation.
	var remaining_lt: int = c.linh_thach
	for pass_natal in [true, false]:
		for raw_b in living_beasts:
			var b: Dictionary = raw_b as Dictionary
			if bool(b.get("is_natal", false)) != pass_natal:
				continue
			has_natal = has_natal or pass_natal
			if bool(b.get("active_in_combat", true)):
				active_beast_count += 1
			if int(b.get("injured_seasons", 0)) > 0:
				any_injured = true
			if int(b.get("loyalty", 0)) < BeastKeeper.loyalty_min_for(gd, c.realm_index, b):
				any_disobedient = true
			if not bool(b.get("hatched_this_season", false)):
				var bill: int = bk.beast_feed_season(c, b)
				beast_feed_lt += bill
				if remaining_lt >= bill:
					remaining_lt -= bill
				else:
					any_unfed_risk = true

	var overloaded: bool = false
	if colony_count > 0:
		overloaded = bool(ck.evaluate_overload_trim(c, s.sheet()).get("overloaded", false))
		for raw_col in c.insect_colonies:
			if not (raw_col is Dictionary):
				continue
			var col: Dictionary = raw_col as Dictionary
			var mode: String = str(col.get("mode", "maintain"))
			if mode != "dormant" and int(col.get("deploy_count", 0)) > 0:
				deployed_colony_count += 1
			if (
				mode == "dormant"
				or bool(col.get("hatched_this_season", false))
				or bool(col.get("evolved_this_season", false))
			):
				continue
			var prepaid: int = maxi(0, int(col.get("prepaid_feed_lt", 0)))
			var due: int = 0
			var diet_ok: bool = true
			if mode == "maintain":
				due = maxi(0, ck.maintain_feed(c, col) - prepaid)
			else:
				var plan: Dictionary = ck.plan_auto_feed(c, col)
				due = int(plan.get("stone_due", 0))
				colony_diet_value += int(plan.get("v_diet_season", 0))
				diet_ok = float(plan.get("shortfall", 0.0)) <= 1e-9 or bool(col.get("stone_substitute", false))
			colony_feed_lt += due
			if diet_ok and remaining_lt >= due:
				remaining_lt -= due
			else:
				any_unfed_risk = true

	var out_of: Dictionary = _build_of(
		look_only,
		event_wait,
		fshare,
		status,
		is_over,
		living_beasts.size(),
		colony_count,
		active_beast_count,
		deployed_colony_count,
		beast_feed_lt,
		colony_feed_lt,
		colony_diet_value,
		overloaded,
		any_injured,
		any_unfed_risk,
		any_disobedient,
		has_natal
	)
	out_of["observer_mode"] = false
	out_of["session_mode"] = _session_mode_of(s)
	out_of["sandbox_mode"] = _is_sandbox_session(s)
	return out_of.duplicate(true)


static func _build_of(
	look_only: bool,
	event_wait: bool,
	fshare: float,
	status: String,
	is_over: bool,
	beast_cnt: int,
	col_cnt: int,
	active_b: int,
	dep_c: int,
	b_feed: int,
	c_feed: int,
	c_diet: int,
	overloaded: bool,
	injured: bool,
	unfed: bool,
	disobedient: bool,
	has_natal: bool
) -> Dictionary:
	var total_feed: int = b_feed + c_feed
	return {
		"look_only": look_only,
		"event_waiting": event_wait,
		"focus_yield_share": fshare,
		"playthrough_status": status,
		"life_over": is_over,
		"beast_count": beast_cnt,
		"colony_count": col_cnt,
		"companion_feed_lt": total_feed,
		"companion_overloaded": overloaded,
		"companion_injured": injured,
		"companion_unfed": unfed,
		"companions":
		{
			"beast_count": beast_cnt,
			"colony_count": col_cnt,
			"active_beast_count": active_b,
			"deployed_colony_count": dep_c,
			"beast_feed_lt": b_feed,
			"colony_feed_lt": c_feed,
			"seasonal_feed_lt": total_feed,
			"colony_diet_value": c_diet,
			"overloaded": overloaded,
			"any_injured": injured,
			"any_unfed_risk": unfed,
			"any_disobedient": disobedient,
			"has_natal": has_natal,
		},
	}


## Snapshot of the player's state, a detached Observer snapshot when `s.player == null` in Observer Mode (`ADR-0017`),
## or `{}` when no session/world/life is active (guidance-layer.md Rule 9, AC-GL-21).
## Preserves `skills` strictly as `Dictionary[String, int]` while adding `skill_labels`, sect/abode/beast summaries,
## and typed power metadata. Pure-peek: 0 DB writes, 0 RNG draws, deep-copied output.
static func take(s: GameSession) -> Dictionary:
	if s == null or s.gd == null or s.db == null:
		return {}
	if s.player == null:
		if not _is_observer_session(s):
			return {}
		var obs_status: String = str(s.playthrough_status)
		if obs_status == "":
			obs_status = "observer"
		return (
			{
				"observer_mode": true,
				"session_mode": _session_mode_of(s),
				"sandbox_mode": _is_sandbox_session(s),
				"name": "",
				"player_name": "",
				"player_id": "",
				"playthrough_status": obs_status,
				"year": s.year,
				"season": s.season,
				"realm_index": -1,
				"stage": -1,
				"level": 0,
				"realm_label": "",
				"tu_vi": 0.0,
				"age": 0.0,
				"lifespan": 0.0,
				"linh_thach": 0,
				"vitality": 1.0,
				"dan_doc": 0.0,
				"tam_ma": 0.0,
				"tree_points": 0,
				"tree_nodes": 0,
				"power": -1,
				"power_rated": false,
				"power_provisional": false,
				"power_label": "Power" if s.ratings_on() else "Chiến lực",
				"power_label_key": "stat.power" if s.ratings_on() else "stat.combat_power",
				"sect_id": "",
				"sect_contribution": 0,
				"sect_standing": {},
				"abode_grade": 0,
				"abode_unpaid_seasons": 0,
				"abode_dormant_count": 0,
				"beasts_count": 0,
				"beasts_injured": 0,
				"colonies_count": 0,
				"location_id": "",
				"location": "",
				"items": {},
				"skills": {},
				"skill_labels": {},
				"alive": false,
			}
			. duplicate(true)
		)
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var sh: StatSheet = s.sheet()
	var items: Dictionary = {}
	for it in db.items_of(c.id):
		if it.kind == "herb" and int(it.get("plot", -1)) >= 0:
			continue
		items[it.id] = {"name": str(it.name), "qty": int(it.get("qty", 1))}
	var skills: Dictionary = {}
	var skill_labels: Dictionary = {}
	for k in c.skills.keys():
		var sk: String = str(k)
		skills[sk] = int(c.skill_level(sk))
		skill_labels[sk] = skill_label(gd, sk)
	var p_info: Dictionary = s.player_power()
	var p_val: float = float(p_info.get("value", -1.0))

	# Sect summary (pure read-only peek, never creating missing standing rows).
	var sect_contrib: int = (
		int(s.sect_members.contribution(c.sect_id, c.id)) if (c.sect_id != "" and s.sect_members != null) else 0
	)
	var sect_standing: Dictionary = {}
	for raw_st in db.all(SectMembers.TABLE):
		if raw_st is Dictionary and str((raw_st as Dictionary).get("person", "")) == c.id:
			var sv: float = float((raw_st as Dictionary).get("standing", 0.0))
			var sid: String = str((raw_st as Dictionary).get("sect", ""))
			if absf(sv) > 1e-6 and sid != "":
				sect_standing[sid] = sv

	# Cave Abode & companion summaries (pure read-only peek).
	var abode_grade: int = 0
	var abode_unpaid: int = 0
	var abode_dormant: int = 0
	if c.home_id != "":
		var hrec: Dictionary = CaveAbode.home_rec(Dictionary(db.get_record("places", c.home_id).get("qi", {})), c.id)
		if not hrec.is_empty():
			abode_grade = CaveAbode.grade_of(hrec)
			abode_unpaid = int(hrec.get("unpaid", 0))
			abode_dormant = Array(hrec.get("dormant", [])).size()

	var beasts_count: int = 0
	var beasts_injured: int = 0
	if s.beasts != null:
		for raw_b in s.beasts.owned(c):
			beasts_count += 1
			if int((raw_b as Dictionary).get("injured_seasons", 0)) > 0:
				beasts_injured += 1

	return (
		{
			"observer_mode": false,
			"session_mode": _session_mode_of(s),
			"sandbox_mode": _is_sandbox_session(s),
			"name": c.name,
			"player_name": c.name,
			"player_id": c.id,
			"playthrough_status": str(s.playthrough_status),
			"year": s.year,
			"season": s.season,
			"realm_index": c.realm_index,
			"stage": c.stage,
			"level": c.level,
			"realm_label": gd.realm_label(c.realm_index, c.stage),
			"tu_vi": c.tu_vi,
			"age": c.age,
			"lifespan": CultivationRules.lifespan(c, gd, sh).total,
			"linh_thach": c.linh_thach,
			"vitality": c.vitality,
			"dan_doc": c.dan_doc,
			"tam_ma": c.tam_ma,
			"tree_points": c.tree_points,
			"tree_nodes": c.tree_nodes.size(),
			"power": roundi(p_val) if p_val >= 0.0 else -1,
			"power_rated": p_val >= 0.0,
			"power_provisional": bool(p_info.get("provisional", false)),
			"power_label": "Power" if s.ratings_on() else "Chiến lực",
			"power_label_key": "stat.power" if s.ratings_on() else "stat.combat_power",
			"sect_id": c.sect_id,
			"sect_contribution": sect_contrib,
			"sect_standing": sect_standing,
			"abode_grade": abode_grade,
			"abode_unpaid_seasons": abode_unpaid,
			"abode_dormant_count": abode_dormant,
			"beasts_count": beasts_count,
			"beasts_injured": beasts_injured,
			"colonies_count": c.insect_colonies.size(),
			"location_id": c.location_id,
			"location": str(db.get_record("places", c.location_id).get("name", "")),
			"items": items,
			"skills": skills,
			"skill_labels": skill_labels,
			"alive": c.alive,
		}
		. duplicate(true)
	)


## Canonical structured changes from [param a] to [param b] (guidance-layer.md Rule 9, Formula F5, AC-GL-21):
## every entry carries all 8 canonical keys `{key, from, to, delta, label_key, params, tone, text}`.
## [param mode] defaults to `"turn"`; `"action"` filters to toast-worthy player-action deltas (suppressing `"time"`
## and silent housekeeping counters so HUD Z1 seasonal arrows stay frozen on free actions).
static func diff(a: Dictionary, b: Dictionary, gd: GameData, mode: String = "turn") -> Array:
	var out: Array = []
	if a.is_empty() or b.is_empty():
		return out
	var is_action: bool = mode == "action"
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4))) if gd != null else 4
	var d_seasons: int = (
		(int(b.get("year", 0)) - int(a.get("year", 0))) * spy + (int(b.get("season", 0)) - int(a.get("season", 0)))
	)
	if (
		not is_action
		and (int(b.get("year", 0)) != int(a.get("year", 0)) or int(b.get("season", 0)) != int(a.get("season", 0)))
	):
		out.append(
			_entry(
				"time",
				d_seasons,
				d_seasons,
				d_seasons,
				"delta.time",
				{"seasons": d_seasons},
				"neutral",
				"%s passed" % _duration(d_seasons, gd)
			)
		)

	# Formula F5 non-time age burn detection (e.g. Cap #23 lifespan burn): fires iff |d_age_extra| >= 0.05.
	# Skip in detached Observer Mode where no player body is aging.
	var any_observer: bool = bool(a.get("observer_mode", false)) or bool(b.get("observer_mode", false))
	if not any_observer:
		var age_a: float = float(a.get("age", 0.0))
		var age_b: float = float(b.get("age", 0.0))
		var d_age_extra: float = (age_b - age_a) - float(d_seasons) / float(spy)
		if absf(d_age_extra) >= AGE_BURN_EPSILON:
			out.append(
				_entry(
					"age_burn",
					age_a,
					age_b,
					d_age_extra,
					"delta.age_burn",
					{"years": d_age_extra},
					"warn" if d_age_extra > 0.0 else "gain",
					"Age burned: %+.1f y" % d_age_extra
				)
			)

	var a_lv: int = int(a.get("level", 0))
	var b_lv: int = int(b.get("level", 0))
	if int(b.get("realm_index", 0)) != int(a.get("realm_index", 0)) or int(b.get("stage", 0)) != int(a.get("stage", 0)):
		var rl_a: String = str(a.get("realm_label", ""))
		var rl_b: String = str(b.get("realm_label", ""))
		out.append(
			_entry(
				"realm",
				rl_a,
				rl_b,
				b_lv - a_lv,
				"delta.realm",
				{"from": rl_a, "to": rl_b},
				"gain",
				"%s → %s" % [rl_a, rl_b]
			)
		)
	elif b_lv != a_lv:
		out.append(
			_entry(
				"realm",
				a_lv,
				b_lv,
				b_lv - a_lv,
				"delta.level",
				{"from": a_lv, "to": b_lv},
				"gain" if b_lv > a_lv else "loss",
				"Level %d → %d" % [a_lv, b_lv]
			)
		)
	elif _moved(a.get("tu_vi", 0.0), b.get("tu_vi", 0.0)):
		out.append(_num("tu_vi", "Tu vi", float(a.get("tu_vi", 0.0)), float(b.get("tu_vi", 0.0)), "delta.tu_vi"))
	if _moved(a.get("lifespan", 0.0), b.get("lifespan", 0.0)):
		out.append(
			_num(
				"lifespan", "Thọ nguyên", float(a.get("lifespan", 0.0)), float(b.get("lifespan", 0.0)), "delta.lifespan"
			)
		)
	_append_int_diff(out, a, b, "linh_thach", "Linh thạch")
	var a_vit: float = float(a.get("vitality", 1.0))
	var b_vit: float = float(b.get("vitality", 1.0))
	if _moved(a_vit * 100.0, b_vit * 100.0):
		var va: int = roundi(a_vit * 100.0)
		var vb: int = roundi(b_vit * 100.0)
		out.append(
			_entry(
				"vitality",
				a_vit,
				b_vit,
				vb - va,
				"delta.vitality",
				{"from": va, "to": vb, "delta": vb - va},
				"gain" if vb > va else "loss",
				"Khí huyết %d%% → %d%%" % [va, vb]
			)
		)
	for k in [["dan_doc", "Đan độc"], ["tam_ma", "Tâm ma"]]:
		var ka: float = float(a.get(k[0], 0.0))
		var kb: float = float(b.get(k[0], 0.0))
		if _moved(ka, kb):
			out.append(_num(k[0], k[1], ka, kb, "delta." + k[0], "warn" if roundi(kb) > roundi(ka) else "gain"))
	_append_int_diff(out, a, b, "tree_points", "Đạo Đồ points")
	_append_int_diff(out, a, b, "tree_nodes", "Open đạo văn")

	var pow_a: int = roundi(float(a.get("power", -1.0)))
	var pow_b: int = roundi(float(b.get("power", -1.0)))
	if pow_a < 0 and pow_b >= 0:
		out.append(
			_entry("power_rated", -1, pow_b, 0, "delta.power.rated", {"rating": pow_b}, "neutral", "Rated: %d" % pow_b)
		)
	elif pow_a >= 0 and pow_b >= 0 and _moved(a.get("power", -1.0), b.get("power", -1.0)):
		out.append(
			_num(
				"power",
				str(b.get("power_label", "Chiến lực")),
				float(a.get("power", 0.0)),
				float(b.get("power", 0.0)),
				"delta.power"
			)
		)

	if str(b.get("location_id", "")) != str(a.get("location_id", "")):
		var loc_a: String = str(a.get("location", ""))
		var loc_b: String = str(b.get("location", ""))
		out.append(
			_entry(
				"location",
				loc_a,
				loc_b,
				0,
				"delta.location",
				{"from": loc_a, "to": loc_b},
				"neutral",
				"%s → %s" % [loc_a, loc_b]
			)
		)

	# Sect deltas
	var sa_id: String = str(a.get("sect_id", ""))
	var sb_id: String = str(b.get("sect_id", ""))
	if sb_id != sa_id:
		out.append(
			_entry(
				"sect_id",
				sa_id,
				sb_id,
				0,
				"delta.sect_id",
				{"from": sa_id, "to": sb_id},
				"gain" if sb_id != "" else "warn",
				"Sect %s → %s" % [sa_id if sa_id != "" else "None", sb_id if sb_id != "" else "None"]
			)
		)
	_append_int_diff(out, a, b, "sect_contribution", "Sect contribution")
	var st_a: Dictionary = Dictionary(a.get("sect_standing", {}))
	var st_b: Dictionary = Dictionary(b.get("sect_standing", {}))
	var st_keys: Dictionary = {}
	for sk in st_a.keys() + st_b.keys():
		st_keys[str(sk)] = true
	var st_sorted: Array = st_keys.keys()
	st_sorted.sort()
	for sid in st_sorted:
		var va_s: float = float(st_a.get(sid, 0.0))
		var vb_s: float = float(st_b.get(sid, 0.0))
		if _moved(va_s, vb_s):
			var ds: int = roundi(vb_s) - roundi(va_s)
			out.append(
				_entry(
					"sect_standing_" + str(sid),
					va_s,
					vb_s,
					ds,
					"delta.sect_standing",
					{"sect_id": str(sid), "from": roundi(va_s), "to": roundi(vb_s), "delta": ds},
					"gain" if ds > 0 else "loss",
					"Sect standing (%s) %d → %d (%+d)" % [str(sid), roundi(va_s), roundi(vb_s), ds]
				)
			)

	# Cave Abode & companion deltas
	_append_int_diff(out, a, b, "abode_grade", "Abode grade", "gain_warn")
	if not is_action:
		_append_int_diff(out, a, b, "abode_unpaid_seasons", "Abode unpaid seasons", "warn_gain")
		_append_int_diff(out, a, b, "abode_dormant_count", "Dormant abode works", "warn_gain")
	_append_int_diff(out, a, b, "beasts_count", "Spirit Beasts")
	_append_int_diff(out, a, b, "beasts_injured", "Injured Spirit Beasts", "warn_gain")
	_append_int_diff(out, a, b, "colonies_count", "Insect Colonies")

	# Skills: preserve snap.skills[k] as int; display human-readable label from skill_labels (never raw "dan_dao").
	var a_skills: Dictionary = a.get("skills", {}) as Dictionary if a.get("skills", null) is Dictionary else {}
	var b_skills: Dictionary = b.get("skills", {}) as Dictionary if b.get("skills", null) is Dictionary else {}
	var b_slabels: Dictionary = (
		b.get("skill_labels", {}) as Dictionary if b.get("skill_labels", null) is Dictionary else {}
	)
	for k in b_skills.keys():
		var sk: String = str(k)
		var lv_a: int = int(a_skills.get(sk, 0))
		var lv_b: int = int(b_skills[sk])
		if lv_b != lv_a:
			var lbl: String = str(b_slabels.get(sk, skill_label(gd, sk)))
			out.append(
				_entry(
					"skill_" + sk,
					lv_a,
					lv_b,
					lv_b - lv_a,
					"delta.skill",
					{"skill": sk, "label": lbl, "from": lv_a, "to": lv_b, "delta": lv_b - lv_a},
					"gain" if lv_b > lv_a else "loss",
					"%s level %d → %d" % [lbl, lv_a, lv_b]
				)
			)

	var a_items: Dictionary = a.get("items", {}) as Dictionary if a.get("items", null) is Dictionary else {}
	var b_items: Dictionary = b.get("items", {}) as Dictionary if b.get("items", null) is Dictionary else {}
	var gained: PackedStringArray = []
	var lost: PackedStringArray = []
	for id in b_items.keys():
		var b_it: Dictionary = b_items[id] as Dictionary if b_items[id] is Dictionary else {}
		var a_it: Dictionary = a_items[id] as Dictionary if (a_items.has(id) and a_items[id] is Dictionary) else {}
		var diff_q: int = int(b_it.get("qty", 0)) - int(a_it.get("qty", 0))
		var iname: String = str(b_it.get("name", str(id)))
		if diff_q > 0:
			gained.append(_item_text(iname, diff_q))
		elif diff_q < 0:
			lost.append(_item_text(iname, -diff_q))
	for id in a_items.keys():
		if not b_items.has(id):
			var a_it2: Dictionary = a_items[id] as Dictionary if a_items[id] is Dictionary else {}
			lost.append(_item_text(str(a_it2.get("name", str(id))), int(a_it2.get("qty", 0))))
	if not gained.is_empty():
		out.append(
			_entry(
				"items_gained",
				"",
				"",
				gained.size(),
				"delta.items_gained",
				{"items": Array(gained)},
				"gain",
				"+ " + ", ".join(gained)
			)
		)
	if not lost.is_empty():
		out.append(
			_entry(
				"items_lost",
				"",
				"",
				-lost.size(),
				"delta.items_lost",
				{"items": Array(lost)},
				"loss",
				"− " + ", ".join(lost)
			)
		)
	if not bool(b.get("observer_mode", false)) and bool(a.get("alive", true)) and not bool(b.get("alive", true)):
		out.append(_entry("alive", true, false, -1, "delta.death", {}, "critical", "DEATH"))
	return out


static func _append_int_diff(
	out: Array, a: Dictionary, b: Dictionary, key: String, label: String, tone_mode: String = ""
) -> void:
	var va: int = int(a.get(key, 0))
	var vb: int = int(b.get(key, 0))
	if vb == va:
		return
	var tone: String = ""
	if tone_mode == "gain_warn":
		tone = "gain" if vb > va else "warn"
	elif tone_mode == "warn_gain":
		tone = "warn" if vb > va else "gain"
	out.append(_num(key, label, float(va), float(vb), "delta." + key, tone))


## True when the value changed as displayed (rounded to whole numbers).
static func _moved(from: Variant, to: Variant) -> bool:
	return roundi(float(from)) != roundi(float(to))


static func _duration(seasons: int, gd: GameData) -> String:
	var per_year: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4))) if gd != null else 4
	if seasons % per_year == 0:
		return "%d year%s" % [seasons / per_year, "" if seasons / per_year == 1 else "s"]
	if seasons < per_year:
		return "%d season%s" % [seasons, "" if seasons == 1 else "s"]
	return "%.2f years" % (float(seasons) / float(per_year))


static func _item_text(item_name: String, qty: int) -> String:
	return item_name if qty == 1 else "%s ×%d" % [item_name, qty]


static func _num(
	key: String, label: String, from: float, to: float, label_key: String = "", tone_override: String = ""
) -> Dictionary:
	var d: int = roundi(to) - roundi(from)
	var tone: String = tone_override if tone_override != "" else ("gain" if d > 0 else ("loss" if d < 0 else "neutral"))
	var lkey: String = label_key if label_key != "" else ("delta." + key)
	return _entry(
		key,
		from,
		to,
		d,
		lkey,
		{"from": roundi(from), "to": roundi(to), "delta": d},
		tone,
		"%s %s → %s (%+d)" % [label, _fmt(from), _fmt(to), d]
	)


static func _fmt(v: float) -> String:
	return str(int(roundf(v)))


static func _entry(
	key: String,
	from: Variant,
	to: Variant,
	delta: Variant,
	label_key: String,
	params: Dictionary,
	tone: String,
	text: String
) -> Dictionary:
	return {
		"key": key,
		"from": from,
		"to": to,
		"delta": delta,
		"label_key": label_key,
		"params": params,
		"tone": tone,
		"text": text
	}
