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
		var sk_map: Variant = sl_file.get("skill_labels", null)
		if sk_map is Dictionary and (sk_map as Dictionary).has(skill_key):
			var entry: Variant = (sk_map as Dictionary)[skill_key]
			if entry is Dictionary and str((entry as Dictionary).get("name", "")) != "":
				return str((entry as Dictionary).get("name", ""))
			elif entry is String and str(entry) != "":
				return str(entry)
		var lbls: Variant = sl_file.get("labels", null)
		if lbls is Dictionary and (lbls as Dictionary).has(skill_key):
			var lentry: Variant = (lbls as Dictionary)[skill_key]
			if lentry is Dictionary and str((lentry as Dictionary).get("name", "")) != "":
				return str((lentry as Dictionary).get("name", ""))
	if _SKILL_FALLBACK_LABELS.has(skill_key):
		return str(_SKILL_FALLBACK_LABELS[skill_key])
	return skill_key.replace("_", " ").capitalize()


## Read-only HUD / window guard and v2 companion summary snapshot (design/ux/beasts-window.md §8, ADR-0006).
## Pure-peek: never mutates [param s], `WorldDB`, `Character`, or `rng`. Returns fail-closed defaults if no life is active.
static func of(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {
			"look_only": true,
			"event_waiting": false,
			"focus_yield_share": 0.0,
			"playthrough_status": KarmicRules.STATUS_ENDED,
			"life_over": true,
			"beast_count": 0,
			"colony_count": 0,
			"companion_feed_lt": 0,
			"companion_overloaded": false,
			"companion_injured": false,
			"companion_unfed": false,
			"companions": {
				"beast_count": 0,
				"colony_count": 0,
				"active_beast_count": 0,
				"deployed_colony_count": 0,
				"beast_feed_lt": 0,
				"colony_feed_lt": 0,
				"seasonal_feed_lt": 0,
				"colony_diet_value": 0,
				"overloaded": false,
				"any_injured": false,
				"any_unfed_risk": false,
				"any_disobedient": false,
				"has_natal": false,
			},
		}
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
	var beast_count: int = living_beasts.size()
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
			if pass_natal:
				has_natal = true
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
		var sh: StatSheet = s.sheet()
		var trim: Dictionary = ck.evaluate_overload_trim(c, sh)
		overloaded = bool(trim.get("overloaded", false))
		for raw_col in c.insect_colonies:
			if not (raw_col is Dictionary):
				continue
			var col: Dictionary = raw_col as Dictionary
			var mode: String = str(col.get("mode", "maintain"))
			if mode != "dormant" and int(col.get("deploy_count", 0)) > 0:
				deployed_colony_count += 1
			if mode == "dormant" or bool(col.get("hatched_this_season", false)) or bool(col.get("evolved_this_season", false)):
				continue
			var prepaid: int = maxi(0, int(col.get("prepaid_feed_lt", 0)))
			if mode == "maintain":
				var due_m: int = maxi(0, ck.maintain_feed(c, col) - prepaid)
				colony_feed_lt += due_m
				if remaining_lt >= due_m:
					remaining_lt -= due_m
				else:
					any_unfed_risk = true
			else:
				var plan: Dictionary = ck.plan_auto_feed(c, col)
				var due_b: int = int(plan.get("stone_due", 0))
				colony_feed_lt += due_b
				colony_diet_value += int(plan.get("v_diet_season", 0))
				var shortfall: float = float(plan.get("shortfall", 0.0))
				var can_cover_diet: bool = shortfall <= 1e-9 or bool(col.get("stone_substitute", false))
				if can_cover_diet and remaining_lt >= due_b:
					remaining_lt -= due_b
				else:
					any_unfed_risk = true

	var total_feed_lt: int = beast_feed_lt + colony_feed_lt
	return {
		"look_only": look_only,
		"event_waiting": event_wait,
		"focus_yield_share": fshare,
		"playthrough_status": status,
		"life_over": is_over,
		"beast_count": beast_count,
		"colony_count": colony_count,
		"companion_feed_lt": total_feed_lt,
		"companion_overloaded": overloaded,
		"companion_injured": any_injured,
		"companion_unfed": any_unfed_risk,
		"companions": {
			"beast_count": beast_count,
			"colony_count": colony_count,
			"active_beast_count": active_beast_count,
			"deployed_colony_count": deployed_colony_count,
			"beast_feed_lt": beast_feed_lt,
			"colony_feed_lt": colony_feed_lt,
			"seasonal_feed_lt": total_feed_lt,
			"colony_diet_value": colony_diet_value,
			"overloaded": overloaded,
			"any_injured": any_injured,
			"any_unfed_risk": any_unfed_risk,
			"any_disobedient": any_disobedient,
			"has_natal": has_natal,
		},
	}.duplicate(true)


## Snapshot of the player's state, or {} when no life is in progress (guidance-layer.md Rule 9, AC-GL-21).
## Preserves `skills` strictly as `Dictionary[String, int]` while adding `skill_labels`, sect/abode/beast summaries,
## and typed power metadata. Pure-peek: 0 DB writes, 0 RNG draws, deep-copied output.
static func take(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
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
	var p_int: int = roundi(p_val) if p_val >= 0.0 else -1
	var p_rated: bool = p_val >= 0.0
	var p_label_key: String = "stat.power" if s.ratings_on() else "stat.combat_power"

	# Sect summary (pure read-only peek, never creating missing standing rows).
	var sect_contrib: int = 0
	if c.sect_id != "" and s.sect_members != null:
		sect_contrib = int(s.sect_members.contribution(c.sect_id, c.id))
	var sect_standing: Dictionary = {}
	if db != null:
		for raw_st in db.all(SectMembers.TABLE):
			if not (raw_st is Dictionary):
				continue
			var st_rec: Dictionary = raw_st as Dictionary
			if str(st_rec.get("person", "")) != c.id:
				continue
			var sv: float = float(st_rec.get("standing", 0.0))
			if absf(sv) > 1e-6:
				var sid: String = str(st_rec.get("sect", ""))
				if sid != "":
					sect_standing[sid] = sv

	# Cave Abode summary (pure read-only peek).
	var abode_grade: int = 0
	var abode_unpaid: int = 0
	var abode_dormant: int = 0
	if c.home_id != "" and db != null:
		var home_p: Dictionary = db.get_record("places", c.home_id)
		var home_qi: Dictionary = Dictionary(home_p.get("qi", {}))
		var hrec: Dictionary = CaveAbode.home_rec(home_qi, c.id)
		if not hrec.is_empty():
			abode_grade = CaveAbode.grade_of(hrec)
			abode_unpaid = int(hrec.get("unpaid", 0))
			abode_dormant = Array(hrec.get("dormant", [])).size()

	# Companion summary (pure read-only peek).
	var beasts_count: int = 0
	var beasts_injured: int = 0
	if s.beasts != null:
		for raw_b in s.beasts.owned(c):
			beasts_count += 1
			if int((raw_b as Dictionary).get("injured_seasons", 0)) > 0:
				beasts_injured += 1
	var colonies_count: int = c.insect_colonies.size()

	return {
		"name": c.name, "player_name": c.name, "player_id": c.id, "playthrough_status": str(s.playthrough_status),
		"year": s.year, "season": s.season,
		"realm_index": c.realm_index, "stage": c.stage, "level": c.level, "realm_label": gd.realm_label(c.realm_index, c.stage),
		"tu_vi": c.tu_vi, "age": c.age, "lifespan": CultivationRules.lifespan(c, gd, sh).total,
		"linh_thach": c.linh_thach, "vitality": c.vitality, "dan_doc": c.dan_doc, "tam_ma": c.tam_ma,
		"tree_points": c.tree_points, "tree_nodes": c.tree_nodes.size(),
		"power": p_int, "power_rated": p_rated, "power_provisional": bool(p_info.get("provisional", false)),
		"power_label": "Power" if s.ratings_on() else "Chiến lực", "power_label_key": p_label_key,
		"sect_id": c.sect_id, "sect_contribution": sect_contrib, "sect_standing": sect_standing,
		"abode_grade": abode_grade, "abode_unpaid_seasons": abode_unpaid, "abode_dormant_count": abode_dormant,
		"beasts_count": beasts_count, "beasts_injured": beasts_injured, "colonies_count": colonies_count,
		"location_id": c.location_id,
		"location": str(db.get_record("places", c.location_id).get("name", "")),
		"items": items, "skills": skills, "skill_labels": skill_labels, "alive": c.alive,
	}.duplicate(true)


## Canonical structured changes from [param a] to [param b] (guidance-layer.md Rule 9, Formula F5, AC-GL-21):
## every entry carries all 8 canonical keys `{key, from, to, delta, label_key, params, tone, text}`.
## [param mode] defaults to `"turn"`; `"action"` filters to toast-worthy player-action deltas (suppressing `"time"`
## and silent housekeeping counters so HUD Z1 seasonal arrows stay frozen on free actions).
static func diff(a: Dictionary, b: Dictionary, gd: GameData, mode: String = "turn") -> Array:
	var out: Array = []
	if a.is_empty() or b.is_empty():
		return out
	var is_action_mode: bool = (mode == "action")
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4))) if gd != null else 4
	var a_year: int = int(a.get("year", 0))
	var b_year: int = int(b.get("year", 0))
	var a_season: int = int(a.get("season", 0))
	var b_season: int = int(b.get("season", 0))
	var d_seasons: int = (b_year - a_year) * spy + (b_season - a_season)
	if not is_action_mode and (b_year != a_year or b_season != a_season):
		out.append(_entry("time", d_seasons, d_seasons, d_seasons, "delta.time", {"seasons": d_seasons}, "neutral", "%s passed" % _duration(d_seasons, gd)))

	# Formula F5 non-time age burn detection (e.g. Cap #23 lifespan burn): fires iff |d_age_extra| >= 0.05.
	var d_age_expected: float = float(d_seasons) / float(spy)
	var d_age_extra: float = (float(b.get("age", 0.0)) - float(a.get("age", 0.0))) - d_age_expected
	if absf(d_age_extra) >= AGE_BURN_EPSILON:
		out.append(_entry(
			"age_burn",
			float(a.get("age", 0.0)),
			float(b.get("age", 0.0)),
			d_age_extra,
			"delta.age_burn",
			{"years": d_age_extra},
			"warn" if d_age_extra > 0.0 else "gain",
			"Age burned: %+.1f y" % d_age_extra
		))

	var a_realm: int = int(a.get("realm_index", 0))
	var b_realm: int = int(b.get("realm_index", 0))
	var a_stage: int = int(a.get("stage", 0))
	var b_stage: int = int(b.get("stage", 0))
	var a_realm_lbl: String = str(a.get("realm_label", ""))
	var b_realm_lbl: String = str(b.get("realm_label", ""))
	var a_level: int = int(a.get("level", 0))
	var b_level: int = int(b.get("level", 0))
	if b_realm != a_realm or b_stage != a_stage:
		out.append(_entry("realm", a_realm_lbl, b_realm_lbl, b_level - a_level, "delta.realm", {"from": a_realm_lbl, "to": b_realm_lbl}, "gain", "%s → %s" % [a_realm_lbl, b_realm_lbl]))
	elif b_level != a_level:
		var d_lv: int = b_level - a_level
		out.append(_entry("realm", a_level, b_level, d_lv, "delta.level", {"from": a_level, "to": b_level}, "gain" if d_lv > 0 else "loss", "Level %d → %d" % [a_level, b_level]))
	elif _moved(a.get("tu_vi", 0.0), b.get("tu_vi", 0.0)):
		out.append(_num("tu_vi", "Tu vi", float(a.get("tu_vi", 0.0)), float(b.get("tu_vi", 0.0)), "delta.tu_vi"))
	if _moved(a.get("lifespan", 0.0), b.get("lifespan", 0.0)):
		out.append(_num("lifespan", "Thọ nguyên", float(a.get("lifespan", 0.0)), float(b.get("lifespan", 0.0)), "delta.lifespan"))
	if int(b.get("linh_thach", 0)) != int(a.get("linh_thach", 0)):
		out.append(_num("linh_thach", "Linh thạch", float(a.get("linh_thach", 0)), float(b.get("linh_thach", 0)), "delta.linh_thach"))
	var a_vit: float = float(a.get("vitality", 1.0))
	var b_vit: float = float(b.get("vitality", 1.0))
	if _moved(a_vit * 100.0, b_vit * 100.0):
		var va: int = roundi(a_vit * 100.0)
		var vb: int = roundi(b_vit * 100.0)
		var dv: int = vb - va
		out.append(_entry("vitality", a_vit, b_vit, dv, "delta.vitality", {"from": va, "to": vb, "delta": dv}, "gain" if dv > 0 else "loss", "Khí huyết %d%% → %d%%" % [va, vb]))
	for k in [["dan_doc", "Đan độc", "delta.dan_doc"], ["tam_ma", "Tâm ma", "delta.tam_ma"]]:
		var ka: float = float(a.get(k[0], 0.0))
		var kb: float = float(b.get(k[0], 0.0))
		if _moved(ka, kb):
			var d_bad: int = roundi(kb) - roundi(ka)
			out.append(_num(k[0], k[1], ka, kb, k[2], "warn" if d_bad > 0 else "gain"))
	if int(b.get("tree_points", 0)) != int(a.get("tree_points", 0)):
		out.append(_num("tree_points", "Đạo Đồ points", float(a.get("tree_points", 0)), float(b.get("tree_points", 0)), "delta.tree_points"))
	if int(b.get("tree_nodes", 0)) != int(a.get("tree_nodes", 0)):
		out.append(_num("tree_nodes", "Open đạo văn", float(a.get("tree_nodes", 0)), float(b.get("tree_nodes", 0)), "delta.tree_nodes"))

	var pow_a: int = roundi(float(a.get("power", -1.0)))
	var pow_b: int = roundi(float(b.get("power", -1.0)))
	if pow_a < 0 and pow_b >= 0:
		out.append(_entry("power_rated", -1, pow_b, 0, "delta.power.rated", {"rating": pow_b}, "neutral", "Rated: %d" % pow_b))
	elif pow_a >= 0 and pow_b >= 0 and _moved(a.get("power", -1.0), b.get("power", -1.0)):
		out.append(_num("power", str(b.get("power_label", "Chiến lực")), float(a.get("power", 0.0)), float(b.get("power", 0.0)), "delta.power"))

	if str(b.get("location_id", "")) != str(a.get("location_id", "")):
		var loc_a: String = str(a.get("location", ""))
		var loc_b: String = str(b.get("location", ""))
		out.append(_entry("location", loc_a, loc_b, 0, "delta.location", {"from": loc_a, "to": loc_b}, "neutral", "%s → %s" % [loc_a, loc_b]))

	# Sect deltas
	var sa_id: String = str(a.get("sect_id", ""))
	var sb_id: String = str(b.get("sect_id", ""))
	if sb_id != sa_id:
		out.append(_entry("sect_id", sa_id, sb_id, 0, "delta.sect_id", {"from": sa_id, "to": sb_id}, "gain" if sb_id != "" else "warn", "Sect %s → %s" % [sa_id if sa_id != "" else "None", sb_id if sb_id != "" else "None"]))
	var ca_c: int = int(a.get("sect_contribution", 0))
	var cb_c: int = int(b.get("sect_contribution", 0))
	if cb_c != ca_c:
		out.append(_num("sect_contribution", "Sect contribution", float(ca_c), float(cb_c), "delta.sect_contribution"))
	var st_a: Dictionary = Dictionary(a.get("sect_standing", {}))
	var st_b: Dictionary = Dictionary(b.get("sect_standing", {}))
	var st_keys: Dictionary = {}
	for sk in st_a.keys():
		st_keys[str(sk)] = true
	for sk in st_b.keys():
		st_keys[str(sk)] = true
	var st_sorted: Array = st_keys.keys()
	st_sorted.sort()
	for sid in st_sorted:
		var va_s: float = float(st_a.get(sid, 0.0))
		var vb_s: float = float(st_b.get(sid, 0.0))
		if _moved(va_s, vb_s):
			var ds: int = roundi(vb_s) - roundi(va_s)
			out.append(_entry(
				"sect_standing_" + str(sid),
				va_s,
				vb_s,
				ds,
				"delta.sect_standing",
				{"sect_id": str(sid), "from": roundi(va_s), "to": roundi(vb_s), "delta": ds},
				"gain" if ds > 0 else "loss",
				"Sect standing (%s) %d → %d (%+d)" % [str(sid), roundi(va_s), roundi(vb_s), ds]
			))

	# Cave Abode deltas
	var ga: int = int(a.get("abode_grade", 0))
	var gb: int = int(b.get("abode_grade", 0))
	if gb != ga:
		var dg: int = gb - ga
		out.append(_num("abode_grade", "Abode grade", float(ga), float(gb), "delta.abode_grade", "gain" if dg > 0 else "warn"))
	if not is_action_mode:
		var ua: int = int(a.get("abode_unpaid_seasons", 0))
		var ub: int = int(b.get("abode_unpaid_seasons", 0))
		if ub != ua:
			var du: int = ub - ua
			out.append(_num("abode_unpaid_seasons", "Abode unpaid seasons", float(ua), float(ub), "delta.abode_unpaid_seasons", "warn" if du > 0 else "gain"))
		var da: int = int(a.get("abode_dormant_count", 0))
		var db_c: int = int(b.get("abode_dormant_count", 0))
		if db_c != da:
			var dd: int = db_c - da
			out.append(_num("abode_dormant_count", "Dormant abode works", float(da), float(db_c), "delta.abode_dormant_count", "warn" if dd > 0 else "gain"))

	# Companion deltas
	var ba_cnt: int = int(a.get("beasts_count", 0))
	var bb_cnt: int = int(b.get("beasts_count", 0))
	if bb_cnt != ba_cnt:
		out.append(_num("beasts_count", "Spirit Beasts", float(ba_cnt), float(bb_cnt), "delta.beasts_count"))
	var ba_inj: int = int(a.get("beasts_injured", 0))
	var bb_inj: int = int(b.get("beasts_injured", 0))
	if bb_inj != ba_inj:
		var di: int = bb_inj - ba_inj
		out.append(_num("beasts_injured", "Injured Spirit Beasts", float(ba_inj), float(bb_inj), "delta.beasts_injured", "warn" if di > 0 else "gain"))
	var ca_col: int = int(a.get("colonies_count", 0))
	var cb_col: int = int(b.get("colonies_count", 0))
	if cb_col != ca_col:
		out.append(_num("colonies_count", "Insect Colonies", float(ca_col), float(cb_col), "delta.colonies_count"))

	# Skills: preserve snap.skills[k] as int; display human-readable label from skill_labels (never raw "dan_dao").
	var a_skills: Dictionary = Dictionary(a.get("skills", {})) if a.get("skills", null) is Dictionary else {}
	var b_skills: Dictionary = Dictionary(b.get("skills", {})) if b.get("skills", null) is Dictionary else {}
	var b_slabels: Dictionary = Dictionary(b.get("skill_labels", {})) if b.get("skill_labels", null) is Dictionary else {}
	for k in b_skills.keys():
		var sk: String = str(k)
		var lv_a: int = int(a_skills.get(sk, 0))
		var lv_b: int = int(b_skills[sk])
		if lv_b != lv_a:
			var lbl: String = str(b_slabels.get(sk, skill_label(gd, sk)))
			var dlv: int = lv_b - lv_a
			out.append(_entry(
				"skill_" + sk,
				lv_a,
				lv_b,
				dlv,
				"delta.skill",
				{"skill": sk, "label": lbl, "from": lv_a, "to": lv_b, "delta": dlv},
				"gain" if dlv > 0 else "loss",
				"%s level %d → %d" % [lbl, lv_a, lv_b]
			))

	var a_items: Dictionary = Dictionary(a.get("items", {})) if a.get("items", null) is Dictionary else {}
	var b_items: Dictionary = Dictionary(b.get("items", {})) if b.get("items", null) is Dictionary else {}
	var gained: PackedStringArray = []
	var lost: PackedStringArray = []
	for id in b_items.keys():
		var b_it: Dictionary = Dictionary(b_items[id]) if b_items[id] is Dictionary else {}
		var a_it: Dictionary = Dictionary(a_items[id]) if (a_items.has(id) and a_items[id] is Dictionary) else {}
		var before: int = int(a_it.get("qty", 0))
		var now_qty: int = int(b_it.get("qty", 0))
		var iname: String = str(b_it.get("name", str(id)))
		if now_qty > before:
			gained.append(_item_text(iname, now_qty - before))
		elif now_qty < before:
			lost.append(_item_text(iname, before - now_qty))
	for id in a_items.keys():
		if not b_items.has(id):
			var a_it2: Dictionary = Dictionary(a_items[id]) if a_items[id] is Dictionary else {}
			lost.append(_item_text(str(a_it2.get("name", str(id))), int(a_it2.get("qty", 0))))
	if not gained.is_empty():
		out.append(_entry("items_gained", "", "", gained.size(), "delta.items_gained", {"items": Array(gained)}, "gain", "+ " + ", ".join(gained)))
	if not lost.is_empty():
		out.append(_entry("items_lost", "", "", -lost.size(), "delta.items_lost", {"items": Array(lost)}, "loss", "− " + ", ".join(lost)))
	if bool(a.get("alive", true)) and not bool(b.get("alive", true)):
		out.append(_entry("alive", true, false, -1, "delta.death", {}, "critical", "DEATH"))
	return out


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


static func _num(key: String, label: String, from: float, to: float, label_key: String = "", tone_override: String = "") -> Dictionary:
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
		"text": text,
	}
