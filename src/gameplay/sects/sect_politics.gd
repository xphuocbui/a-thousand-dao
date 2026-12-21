class_name SectPolitics
extends RefCounted

## The politics between sects (design/gdd/sects.md rules 3-6, 12-13, 16-18 and States; Formulas F5, F5b, F6, F7, F8,
## F9, F18): each season the dials move toward their need, attitudes between sects move toward their target, pacts and
## feuds form and end, feuds become wars, wars resolve on strength, a won war moves a site, a vassal or a region (the
## map follows through [MapChange]), and vassals' loyalty moves and a Defiant vassal acts. Values are
## sects_members.json's [code]politics[/code] block. Draws come from a stream keyed on the game seed, season and pair,
## so a reload resolves the same.
##
## State: each sect record keeps [code]attitude[/code] {sect id: A}, [code]grudge[/code] {sect id: g},
## [code]relation[/code] {sect id: "peace" | "pact" | "feud" | "war" | "truce"}, [code]truce[/code] {sect id: seasons
## left}, [code]wars[/code] [sect ids], [code]s0[/code] (its strength at the start), [code]state[/code] (Thriving /
## Steady / Strained / Collapsing / Fallen) and, for a minor sect, [code]loyalty[/code] and [code]loyalty_state[/code]
## ([code]"loyal"[/code] | [code]"restless"[/code] | [code]"defiant"[/code] | [code]"rebelling"[/code] | [code]"independent"[/code]).
## The wars themselves are the world record [code]w_wars[/code].
##
## Usage:
## [codeblock]
## SectPolitics.setup(gd, db)                       # once, at world generation
## var news := SectPolitics.season(gd, db, money, year, season, seed)
## [/codeblock]

const WARS := "w_wars"
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")
const _REL_NAMES: PackedStringArray = ["peace", "pact", "feud", "war", "truce"]
const _REL_CODE := {"peace": 0, "pact": 1, "feud": 2, "war": 3, "truce": 4}

## Fallback organic Great Sect shatter & schism thresholds (Backlog #1).
const ORGANIC_MACRO_MIN_YEAR := 1215
const ORGANIC_SCHISM_COOLDOWN_YEARS := 45
const ORGANIC_GLOBAL_SHATTER_COOLDOWN_YEARS := 20
const ORGANIC_GLOBAL_SCHISM_COOLDOWN_YEARS := 24
const ORGANIC_SHATTER_MIN_GREATS := 5
const EMERGENT_SECT_MIN_YEAR := 1250
const EMERGENT_COLLAPSE_SEASONS := 8
const EMERGENT_CRITICAL_LOYALTY := 15.0
const EMERGENT_SPLINTER_CRISIS_SEASONS := 1
const EMERGENT_SPLINTER_PROLONGED_SEASONS := 6
const EMERGENT_SPLINTER_SEASONS := 6

## Fallback fallen-sect loyalist drift tuning (overridden by `sects_members.json:politics.fallen_loyalist_drift`).
const FALLEN_DRIFT_BASE_CHANCE := 0.12
const FALLEN_DRIFT_PER_SEASON_STEP := 0.02
const FALLEN_DRIFT_MAX_CHANCE := 0.45
const FALLEN_DRIFT_TRANSFER_SHARE := 0.55
const FALLEN_DRIFT_LEADER_MULT := 0.65
const FALLEN_DRIFT_ELDER_MULT := 0.80

## Player-initiated sect diplomacy action identifiers (FP-72b) and Elder/Head strategic levers.
const DIPLOMACY_ACTION_TRUCE := "propose_truce"
const DIPLOMACY_ACTION_RALLY := "rally_war_banner"
const DIPLOMACY_ACTION_ENVOY := "send_pact_envoy"
const LEVER_VASSAL_DECREE := "lever_vassal_decree"
const LEVER_NUDGE_DIAL := "lever_nudge_dial"
const LEVER_PETITION_THIEN_XU := "lever_petition_thien_xu"

const _ELDER_RANKS := ["truong_lao", "tong_chu"]
const _WAR_BANNER_RANKS := ["noi_mon", "truong_lao", "tong_chu"]
## Fallback defaults only; canonical values live in `sects_members.json["politics"]["player_diplomacy"]`.
const _DIPLO_COOLDOWN_TRUCE := 4
const _DIPLO_COOLDOWN_RALLY := 4
const _DIPLO_COOLDOWN_ENVOY := 4
const _TRUCE_CONTRIB_COST := 200
const _TRUCE_STONE_COST := 300
const _RALLY_STONE_COST := 120
const _RALLY_CONTRIB_GAIN := 40
const _RALLY_STANDING_GAIN := 4.0
const _RALLY_WARSCORE_BASE := 6
const _ENVOY_CONTRIB_COST := 150
const _ENVOY_STONE_COST := 200
const _ENVOY_ATTITUDE_BASE := 12.0

static var _att_mat_buf := PackedFloat64Array()
static var _rel_mat_buf := PackedByteArray()
static var _grudge_mat_buf := PackedFloat64Array()
static var _truce_mat_buf := PackedInt32Array()

static var _adj: Dictionary = {}
static var _adj_gd_id: int = 0
static var _held: Dictionary = {}
static var _for_db: int = 0
static var _bp: Dictionary = {}
static var _pulls: Dictionary = {}
static var _season_key: int = 0
static var _seed_s: String = ""
static var _fr: Dictionary = {}
static var _site_v: Dictionary = {}
static var _site_v_db: int = 0
static var _site_v_nplaces: int = -1
static var _site_v_places_ver: int = -1
static var _mat_gd_id: int = 0
static var _mat_db_id: int = 0
static var _mat_holders := PackedStringArray()
static var _mat_valid: bool = false
static var _great_idx: Dictionary = {}
static var _great_n: int = 0
static var _borders_mat := PackedInt32Array()
static var _fr_mat := PackedFloat64Array()
static var _season_pulls: Dictionary = {}
static var _in_season_db: int = 0
static var _fallen: Dictionary = {}
## Number of living cultivators killed by war losses during the most recent [method season] call (for S4 intake count).
static var last_war_deaths: int = 0
## Records of living cultivators killed by war losses during the most recent [method season] call (for S2->S7 counters).
static var last_war_dead_recs: Array = []
## Records of any founders who joined a newly founded minor sect during [method season] (for S2->S7 counters).
static var last_founded_founders: Array = []
## Sect id from which the living player was released by an emergent minor-sect collapse during the most recent [method season] call ("" if none).
static var last_released_player_sect_id: String = ""
static var _evictor_registered: bool = false


static func _ensure_evictor_registered() -> void:
	if not _evictor_registered:
		_evictor_registered = true
		WorldDB.register_cache_evictor(&"SectPolitics", Callable(SectPolitics, "evict_db_cache"))


## Evicts all cached per-WorldDB state for [param db_id] without touching global GameData caches.
static func evict_db_cache(db_id: int) -> void:
	if db_id == 0:
		return
	if _for_db == db_id:
		_for_db = 0
		_held = {}
		_bp = {}
		_pulls = {}
		_fr = {}
		_season_key = 0
		_seed_s = ""
		_fallen = {}
		last_war_deaths = 0
		last_war_dead_recs = []
		last_founded_founders = []
		last_released_player_sect_id = ""
	if _site_v_db == db_id:
		_site_v_db = 0
		_site_v_nplaces = -1
		_site_v_places_ver = -1
		_site_v = {}
	if _mat_db_id == db_id:
		_mat_db_id = 0
		_mat_gd_id = 0
		_mat_valid = false
		_mat_holders.clear()
		_great_idx = {}
		_great_n = 0
		_borders_mat.clear()
		_fr_mat.clear()
	if _in_season_db == db_id:
		_in_season_db = 0
		_season_pulls = {}


## Invalidates cached site value and border-matrix caches for [param db].
static func invalidate_site_v(db: WorldDB) -> void:
	var did: int = db.get_instance_id()
	if _site_v_db == did:
		_site_v_nplaces = -1
		_site_v_places_ver = -1
	if _mat_db_id == did:
		_mat_valid = false


static func _cfg(gd: GameData) -> Dictionary:
	return gd.file("sects_members").get("politics", {})


static func _ck_cfg(gd: GameData) -> Dictionary:
	return _cfg(gd).get("compact_keeper", {})


static func _organic_macro_cfg(gd: GameData) -> Dictionary:
	if gd == null:
		return {}
	var raw: Variant = _cfg(gd).get("organic_macro", null)
	return raw as Dictionary if raw is Dictionary else {}


static func _jitter_float(base_val: float, jitter_pct: float, key: String) -> float:
	if jitter_pct <= 0.0:
		return base_val
	var h: int = int(RngUtils.stable_hash(key) % 1001)
	var u: float = (float(h) / 500.0) - 1.0  # [-1.0, +1.0]
	return base_val * (1.0 + u * jitter_pct)


## Deterministic per-seed sect-instability weighting (`0.65x..1.55x`) so different Great Sects
## fracture across different seeds instead of one large sect repeating on every seed.
static func schism_seed_bias(game_seed: String, sid: String) -> float:
	var h: int = int(RngUtils.stable_hash("%s:%s:schism_seed_bias" % [game_seed, sid]) % 10001)
	return 0.65 + (float(h) / 10000.0) * 0.90


static func _jitter_int_cd(base_val: int, jitter_pct: float, key: String) -> int:
	return maxi(1, int(roundf(_jitter_float(float(base_val), jitter_pct, key))))


## Pure deterministic organic Great Sect shatter/schism tuning helper combining
## `sects_members.json:politics.organic_macro`, ±30% per-sect/seed jitter, and `StorytellerRules`.
static func organic_macro_tuning(
	gd: GameData, db: WorldDB, game_seed: String, sid: String = "", last_event_year: int = -9999
) -> Dictionary:
	var om: Dictionary = _organic_macro_cfg(gd)
	var min_year: int = int(om.get("min_year", ORGANIC_MACRO_MIN_YEAR))
	var init_delay_max: int = maxi(0, int(om.get("initial_schism_delay_max_years", 20)))
	var base_sect_schism_cd: int = maxi(1, int(om.get("schism_cooldown_years", ORGANIC_SCHISM_COOLDOWN_YEARS)))
	var base_global_shatter_cd: int = maxi(1, int(om.get("global_shatter_cooldown_years", ORGANIC_GLOBAL_SHATTER_COOLDOWN_YEARS)))
	var base_global_schism_cd: int = maxi(1, int(om.get("global_schism_cooldown_years", ORGANIC_GLOBAL_SCHISM_COOLDOWN_YEARS)))
	var base_overext_sect_cd: int = maxi(1, int(om.get("overextended_schism_cooldown_years", 24)))
	var base_overext_global_cd: int = maxi(1, int(om.get("overextended_global_schism_cooldown_years", 14)))
	var jitter_pct: float = clampf(float(om.get("cooldown_jitter_pct", 0.30)), 0.0, 0.50)
	var base_min_greats: int = maxi(2, int(om.get("shatter_min_greats", ORGANIC_SHATTER_MIN_GREATS)))
	var grace_seasons: int = maxi(0, int(om.get("promotion_shatter_grace_seasons", 40)))
	var shatter_min_members: int = maxi(1, int(om.get("shatter_min_members", 50)))
	var base_shatter_small: float = float(om.get("shatter_threshold_small", 90.0))
	var base_shatter_large: float = float(om.get("shatter_threshold_large", 120.0))
	var base_schism_thr: float = float(om.get("schism_threshold", 100.0))

	var st_war: float = StorytellerRules.mult(db, "war_mult", gd)
	var st_crisis: float = StorytellerRules.mult(db, "crisis_freq_mult", gd)
	var st_shatter_rate: float = clampf(0.55 * st_war + 0.45 * st_crisis, 0.25, 3.0)
	var st_schism_rate: float = clampf(0.50 * st_war + 0.50 * st_crisis, 0.25, 3.0)
	var shatter_cd_scale: float = clampf(1.0 / pow(st_shatter_rate, 0.85), 0.45, 2.20)
	var schism_cd_scale: float = clampf(1.0 / pow(st_schism_rate, 0.85), 0.45, 2.20)
	var shatter_thr_scale: float = 1.0 / clampf(pow(st_shatter_rate, 0.55), 0.55, 1.55)
	var schism_thr_scale: float = 1.0 / clampf(pow(st_schism_rate, 0.55), 0.55, 1.55)

	var init_off: int = (
		int(RngUtils.stable_hash("first_schism_open:%s" % game_seed) % (init_delay_max + 17))
		if init_delay_max > 0
		else 0
	)
	var first_schism_min_year: int = min_year + int(roundf(float(init_off) * clampf(schism_cd_scale, 0.50, 1.60)))
	var shatter_min_greats: int = (
		(base_min_greats + 2 if st_shatter_rate <= 0.60 else base_min_greats + 1)
		if st_shatter_rate < 0.80
		else (maxi(3, base_min_greats - 1) if st_shatter_rate > 1.30 else base_min_greats)
	)
	var k_tag: String = "%s:%s:%d" % [game_seed, sid, last_event_year]
	# Deterministic per-seed +/-8 year schism cooldown spread bounded cleanly inside the +/-jitter_pct
	# envelope so standard seeds never cluster schisms in narrow year windows while honoring +/-30% bounds.
	var scaled_g_sch: int = int(roundf(float(base_global_schism_cd) * schism_cd_scale))
	var scaled_s_sch: int = int(roundf(float(base_sect_schism_cd) * schism_cd_scale))
	var g_sch_lo: int = maxi(8, int(floorf(float(scaled_g_sch) * (1.0 - jitter_pct))))
	var g_sch_hi: int = maxi(g_sch_lo, int(ceilf(float(scaled_g_sch) * (1.0 + jitter_pct))))
	var s_sch_lo: int = maxi(14, int(floorf(float(scaled_s_sch) * (1.0 - jitter_pct))))
	var s_sch_hi: int = maxi(s_sch_lo, int(ceilf(float(scaled_s_sch) * (1.0 + jitter_pct))))
	var seed_schism_cd_jit: int = int(RngUtils.stable_hash("schism_seed_cd_jit:" + k_tag) % 17) - 8
	var eff_g_sch_cd: int = clampi(
		_jitter_int_cd(scaled_g_sch, jitter_pct * 0.5, "cd_gsch:" + k_tag) + seed_schism_cd_jit,
		g_sch_lo,
		g_sch_hi
	)
	var eff_s_sch_cd: int = clampi(
		_jitter_int_cd(scaled_s_sch, jitter_pct * 0.65, "cd_ssch:" + k_tag) + seed_schism_cd_jit,
		s_sch_lo,
		s_sch_hi
	)
	var eff_sch_thr: float = _jitter_float(base_schism_thr * schism_thr_scale, maxf(jitter_pct, 0.32), "thr_sch:" + k_tag)
	if st_schism_rate <= 0.70:
		# Widen seed-sensitive variance under calm presets (`peaceful_dao`) so schism counts vary
		# organically across seeds (e.g. 2..5) instead of locking at identically 4 while staying < Standard.
		var calm_h: int = int(RngUtils.stable_hash("calm_schism_seed:%s" % game_seed) % 1001)
		var calm_scale: float = 0.78 + (float(calm_h) / 1000.0) * 0.80 # [0.78, 1.58]
		eff_g_sch_cd = maxi(16, int(roundf(float(eff_g_sch_cd) * calm_scale)))
		eff_sch_thr = clampf(eff_sch_thr * lerpf(0.85, 1.45, float(calm_h) / 1000.0), 85.0, 260.0)
	return {
		"min_year": min_year,
		"first_schism_min_year": first_schism_min_year,
		"jitter_pct": jitter_pct,
		"st_war_mult": st_war,
		"st_crisis_mult": st_crisis,
		"st_shatter_rate": st_shatter_rate,
		"st_schism_rate": st_schism_rate,
		"global_shatter_cd": _jitter_int_cd(int(roundf(float(base_global_shatter_cd) * shatter_cd_scale)), jitter_pct, "cd_gshat:" + k_tag),
		"global_schism_cd": eff_g_sch_cd,
		"sect_schism_cd": eff_s_sch_cd,
		"overext_global_schism_cd": _jitter_int_cd(int(roundf(float(base_overext_global_cd) * schism_cd_scale)), jitter_pct, "cd_ogsch:" + k_tag),
		"overext_sect_schism_cd": _jitter_int_cd(int(roundf(float(base_overext_sect_cd) * schism_cd_scale)), jitter_pct, "cd_ossch:" + k_tag),
		"shatter_thr_small": _jitter_float(base_shatter_small * shatter_thr_scale, jitter_pct * 0.65, "thr_shs:" + k_tag),
		"shatter_thr_large": _jitter_float(base_shatter_large * shatter_thr_scale, jitter_pct * 0.65, "thr_shl:" + k_tag),
		"schism_thr": eff_sch_thr,
		"grace_seasons": grace_seasons,
		"shatter_min_members": shatter_min_members,
		"shatter_min_greats": shatter_min_greats,
	}


static func _emergent_cfg(gd: GameData) -> Dictionary:
	if gd == null:
		return {}
	var root: Dictionary = gd.file("sects_members")
	var top: Variant = root.get("emergent", null)
	if top is Dictionary:
		return top as Dictionary
	var pol_em: Variant = _cfg(gd).get("emergent", null)
	return pol_em as Dictionary if pol_em is Dictionary else {}


static func _is_compact_keeper(s: Dictionary) -> bool:
	return str(s.get("doctrine", "")) == "compact_keeper"


static func _border_half(h1: Dictionary, h2: Dictionary) -> Array:
	var bord: int = 0
	var v_sum: float = 0.0
	for cid in h1:
		var hit: bool = false
		for nb in _adj.get(cid, []):
			if h2.has(int(nb)):
				bord += 1
				hit = true
		if hit:
			v_sum += float(_site_v.get(cid, 0.0))
	return [bord, v_sum]


static func _begin(gd: GameData, db: WorldDB) -> void:
	_ensure_evictor_registered()
	var new_db: int = db.get_instance_id()
	if _for_db != new_db:
		_for_db = new_db
		_pulls = {}
		_mat_valid = false
	_bp = {}
	var gid: int = gd.get_instance_id()
	var adj_rebuilt: bool = false
	if (
		_adj_gd_id != gid
		or _adj.is_empty()
		or not is_instance_id_valid(_adj_gd_id)
		or not is_same(instance_from_id(_adj_gd_id), gd)
	):
		_adj = {}
		for r in gd.file(ContinentData.DATA_FILE).get("regions", []):
			var nbs: Array = []
			for n in r.get("neighbours", []):
				nbs.append(int(n.region))
			_adj[int(r.id)] = nbs
		_adj_gd_id = gid
		adj_rebuilt = true
	var regions: Array = db.all("regions")
	var n_reg: int = regions.size()
	var holders_changed: bool = (
		not _mat_valid or _mat_db_id != new_db or _mat_gd_id != gid or adj_rebuilt or _mat_holders.size() != n_reg
	)
	if not holders_changed:
		for ri in n_reg:
			if str((regions[ri] as Dictionary).get("holder", "")) != _mat_holders[ri]:
				holders_changed = true
				break
	var n_pl: int = db.count("places")
	var pl_ver: int = db.places_version()
	var need_site_v: bool = _site_v_db != new_db or _site_v_nplaces != n_pl or _site_v_places_ver != pl_ver
	if not holders_changed and not need_site_v:
		return
	var cid_of := {}
	if holders_changed:
		_held = {}
		_mat_holders.resize(n_reg)
		for ri in n_reg:
			var r: Dictionary = regions[ri]
			var h: String = str(r.get("holder", ""))
			_mat_holders[ri] = h
			if not _held.has(h):
				_held[h] = {}
			var rcid: int = int(r.get("continent_id", -1))
			(_held[h] as Dictionary)[rcid] = true
			if need_site_v:
				cid_of[str(r.id)] = rcid
	elif need_site_v:
		for ri in n_reg:
			cid_of[str((regions[ri] as Dictionary).id)] = int((regions[ri] as Dictionary).get("continent_id", -1))
	if need_site_v:
		_site_v = {}
		var unit: Dictionary = gd.file(MapProduction.DATA_FILE).get("unit_value", {})
		for p in db.all("places"):
			var site: Dictionary = p.get("site", {})
			if site.is_empty() or bool(p.get("hidden", false)):
				continue
			var cid: int = int(cid_of.get(str(p.get("region_id", "")), -1))
			_site_v[cid] = (
				float(_site_v.get(cid, 0.0))
				+ float(site.get("base_output", 0.0)) * float(unit.get(str(site.get("resource", "")), 1.0))
			)
		_site_v_db = new_db
		_site_v_nplaces = n_pl
		_site_v_places_ver = pl_ver
	_fr = {}
	var holder_ids: Array = []
	for hk in _held:
		if str(hk) != "":
			holder_ids.append(str(hk))
	holder_ids.sort()
	var g_n: int = holder_ids.size()
	_great_n = g_n
	_great_idx = {}
	for i in g_n:
		_great_idx[holder_ids[i]] = i
	_borders_mat.resize(g_n * g_n)
	_borders_mat.fill(0)
	_fr_mat.resize(g_n * g_n)
	_fr_mat.fill(0.0)
	var c: Dictionary = _cfg(gd)
	var fr_max: float = float(c.get("fr_max", 0.0))
	var fr_v_half: float = float(c.get("fr_v_half", 0.0))
	for ia in g_n:
		var ha: Dictionary = _held[holder_ids[ia]]
		for ib in range(ia + 1, g_n):
			var hb: Dictionary = _held[holder_ids[ib]]
			var ab: Array = _border_half(ha, hb)
			var ba: Array = _border_half(hb, ha)
			_borders_mat[ia * g_n + ib] = int(ab[0])
			_borders_mat[ib * g_n + ia] = int(ba[0])
			var v_sum: float = float(ab[1]) + float(ba[1])
			if v_sum > 0.0 and fr_v_half > 0.0:
				var fr_v: float = float(roundi(fr_max * (1.0 - pow(2.0, -v_sum / fr_v_half))))
				_fr_mat[ia * g_n + ib] = fr_v
				_fr_mat[ib * g_n + ia] = fr_v
	_mat_gd_id = gid
	_mat_db_id = new_db
	_mat_valid = true


static func _active(db: WorldDB) -> Array:
	var out: Array = []
	for s in db.all("sects"):
		if str(s.get("status", "")) == "active":
			out.append(s)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	return out


static func _greats(db: WorldDB) -> Array:
	return _active(db).filter(func(s): return str(s.get("kind", "")) == "great")


static func _extract_sect_vecs(gd: GameData, db: WorldDB, sects: Array, with_speed: bool) -> Dictionary:
	var n: int = sects.size()
	var ids := PackedStringArray()
	ids.resize(n)
	var align_code := PackedInt32Array()
	align_code.resize(n)
	var align_extra := {"chinh": 0, "ma": 1, "trung": 2}
	var great_gidx := PackedInt32Array()
	great_gidx.resize(n)
	var align_factors := PackedFloat64Array()
	align_factors.resize(n)
	var bias_all := PackedFloat64Array()
	bias_all.resize(n)
	var bias_rivals := PackedFloat64Array()
	bias_rivals.resize(n)
	var bias_opp := PackedFloat64Array()
	bias_opp.resize(n)
	var bias_from_right := PackedFloat64Array()
	bias_from_right.resize(n)
	var bp_vals := PackedFloat64Array()
	bp_vals.resize(n)
	var spd_hostile := PackedFloat64Array()
	var spd_friendly := PackedFloat64Array()
	var pact_lines := PackedFloat64Array()
	var s_atts: Array = []
	var s_rels: Array = []
	var pact_line_def: float = float(_cfg(gd).pact_line)
	var ck_hostile_mult: float = maxf(0.0, float(_ck_cfg(gd).get("peacekeeper_hostile_mult", 1.0)))
	if with_speed:
		spd_hostile.resize(n)
		spd_friendly.resize(n)
		pact_lines.resize(n)
	for i in n:
		var s: Dictionary = sects[i]
		var sid: String = str(s.id)
		ids[i] = sid
		var al_s: String = str(s.get("alignment", ""))
		if not align_extra.has(al_s):
			align_extra[al_s] = align_extra.size()
		align_code[i] = int(align_extra[al_s])
		great_gidx[i] = int(_great_idx.get(sid, -1)) if str(s.get("kind", "")) == "great" else -1
		var pl: Dictionary = pulls_of(gd, db, s)
		align_factors[i] = float(pl.get("alignment_factor", 1.0))
		bias_all[i] = float(pl.get("bias_from_all", 0.0))
		var bd: Dictionary = pl.get("bias_dir", {})
		bias_rivals[i] = float(bd.get("rivals", 0.0))
		bias_opp[i] = float(bd.get("opposite", 0.0))
		bias_from_right[i] = float(bd.get("from_righteous", 0.0))
		bp_vals[i] = float(_bp.get(sid, 0.0))
		if with_speed:
			var spd: Dictionary = pl.get("attitude_speed", {})
			spd_hostile[i] = float(spd.get("hostile", 1.0)) * (ck_hostile_mult if _is_compact_keeper(s) else 1.0)
			spd_friendly[i] = float(spd.get("friendly", 1.0))
			var pline: float = float(pl.get("pact_line", pact_line_def))
			pact_lines[i] = pact_line_def if pline == INF else pline
			s_atts.append(s.attitude)
			s_rels.append(s.get("relation", {}))
	return {
		"ids": ids,
		"align_code": align_code,
		"great_gidx": great_gidx,
		"align_factors": align_factors,
		"bias_all": bias_all,
		"bias_rivals": bias_rivals,
		"bias_opp": bias_opp,
		"bias_from_right": bias_from_right,
		"bp_vals": bp_vals,
		"spd_hostile": spd_hostile,
		"spd_friendly": spd_friendly,
		"pact_lines": pact_lines,
		"s_atts": s_atts,
		"s_rels": s_rels,
	}


## Once at world generation: attitudes start at their target, authored grudges (World Generation rule 7) are loaded,
## every pair starts at peace (or feud where the attitude is already below the feud line), and each great sect's
## starting strength S0 is stored (F9's seat protection).
static func setup(gd: GameData, db: WorldDB, grudges: Array = []) -> void:
	var by_key := {}
	for s in db.all("sects"):
		by_key[str(s.get("key", ""))] = str(s.id)
	_begin(gd, db)
	var sects := _active(db)
	for s in sects:
		s["attitude"] = {}
		s["grudge"] = {}
		s["relation"] = {}
		s["truce"] = {}
		s["wars"] = []
		if str(s.get("kind", "")) == "minor":
			var loy: Variant = s.get("loyalty", null)
			s["loyalty"] = 60.0 if loy == null else float(loy)
			s["loyalty_state"] = loyalty_state(gd, float(s.loyalty))
	for g in grudges:
		if not (g is Dictionary):
			continue
		var pair: Array = Array(g.get("pair", []))
		if pair.size() < 2:
			continue
		var a: String = str(by_key.get(str(pair[0]), ""))
		var b: String = str(by_key.get(str(pair[1]), ""))
		if a == "" or b == "":
			continue
		var sa: Dictionary = db.get_record("sects", a)
		var sb: Dictionary = db.get_record("sects", b)
		if sa.is_empty() or sb.is_empty() or not sa.has("relation") or not sb.has("relation"):
			continue
		var kind: String = str(g.get("kind", "")).strip_edges().to_lower()
		if kind == "pact" or kind == "counter_coalition":
			_set_relation(sa, sb, "pact")
		else:
			sa.grudge[b] = float(g.get("g", 0.0))
			sb.grudge[a] = float(g.get("g", 0.0))
	var greats: Array = sects.filter(func(s): return str(s.get("kind", "")) == "great")
	var strength := strengths(gd, db, sects)
	_bp = _season_bp(db, strength, greats)
	_in_season_db = db.get_instance_id()
	_season_pulls = {}
	var c: Dictionary = _cfg(gd)
	var align_same: float = float(c.align_same)
	var align_opposed: float = float(c.align_opposed)
	var b_k: float = float(c.b_k)
	var p_k: float = float(c.p_k)
	var feud_line: float = float(c.feud_line)
	var v: Dictionary = _extract_sect_vecs(gd, db, sects, false)
	var n_s: int = sects.size()
	for i in n_s:
		var s: Dictionary = sects[i]
		var sid: String = v.ids[i]
		var att_d: Dictionary = s.attitude
		var rel_d: Dictionary = s.relation
		var gr_d: Dictionary = s.grudge
		var has_gr: bool = not gr_d.is_empty()
		var ai: int = v.align_code[i]
		var af_i: float = v.align_factors[i]
		var gi: int = v.great_gidx[i]
		var gi_row: int = gi * _great_n
		for j in n_s:
			if i == j:
				continue
			var oid: String = v.ids[j]
			var aj: int = v.align_code[j]
			var opp: bool = (ai == 0 and aj == 1) or (ai == 1 and aj == 0)
			var al: float = (align_same if ai == aj else (align_opposed if opp else 0.0)) * af_i
			var bord: int = 0
			var fr_v: float = 0.0
			if gi >= 0 and v.great_gidx[j] >= 0:
				var cell: int = gi_row + v.great_gidx[j]
				bord = _borders_mat[cell]
				fr_v = _fr_mat[cell]
			var pull: float = (
				v.bias_all[j]
				+ (v.bias_rivals[i] if bord > 0 else 0.0)
				+ (v.bias_opp[i] if opp else 0.0)
				+ (v.bias_from_right[j] if ai == 0 else 0.0)
			)
			var is_pact: bool = str(rel_d.get(oid, "")) == "pact"
			var tgt: float = (
				al
				+ b_k * bord
				+ (p_k if is_pact else 0.0)
				+ (float(gr_d.get(oid, 0.0)) if has_gr else 0.0)
				+ pull
				- v.bp_vals[j]
				- fr_v
			)
			att_d[oid] = tgt
			if not is_pact:
				rel_d[oid] = "feud" if tgt <= feud_line else "peace"
		s["s0"] = float(strength.get(sid, 0.0))
	_in_season_db = 0
	_season_pulls = {}
	_bp = {}
	for g in greats:
		g["minor_start"] = SectEconomy.vassals(db, g).size()
	var init_yr: int = int(db.peek_record("world", "w_meta").get("year", 1200))
	db.put("world", {
		"id": WARS,
		"wars": [],
		"next": 1,
		"last_war_activity_year": init_yr,
		"y1201_flashpoints_seeded": false,
		"opening_flashpoints": [],
	})


## The loyalty state of a minor sect at [param loy] (States: Loyal 60+, Restless 30-59, Defiant below the break line;
## returns [code]"independent"[/code] when [param has_lord] is false, e.g. after breaking away from a suzerain).
static func loyalty_state(gd: GameData, loy: float, has_lord: bool = true) -> String:
	if not has_lord:
		return "independent"
	var c: Dictionary = _cfg(gd)
	return "loyal" if loy >= float(c.loyal_line) else ("restless" if loy >= float(c.break_line) else "defiant")


static func _flush_realm_buckets(buckets: Array, rec_by_id: Dictionary) -> Array:
	var out: Array = []
	for rl in 5:
		var b: Array = buckets[rl]
		if b.size() > 1:
			b.sort()
		for spid in b:
			out.append(rec_by_id[spid])
	return out


static func _sorted_war_members(db: WorldDB, sid: String) -> Array:
	var srec: Dictionary = db.get_record("sects", sid)
	var mem_ids: Array = srec.get("members", [])
	var buckets: Array = [[], [], [], [], []]
	var rec_by_id := {}
	if not mem_ids.is_empty():
		var live_ids: Array = []
		var pruned: bool = false
		for pid in mem_ids:
			var spid: String = str(pid)
			var p: Dictionary = db.peek_record("people", spid)
			if p.is_empty() or not bool(p.get("alive", false)) or str(p.get("sect_id", "")) != sid:
				pruned = true
				continue
			live_ids.append(spid)
			if not bool(p.get("is_beast", false)) and not bool(p.get("is_player", false)) and not p.has("cast_key"):
				(buckets[clampi(int(p.get("realm_index", 0)), 0, 4)] as Array).append(spid)
				rec_by_id[spid] = p
		if pruned:
			srec["members"] = live_ids
	else:
		for p in db.living_raw():
			if (
				bool(p.get("alive", false))
				and not bool(p.get("is_beast", false))
				and not bool(p.get("is_player", false))
				and not p.has("cast_key")
				and str(p.get("sect_id", "")) == sid
			):
				var spid: String = str(p.id)
				(buckets[clampi(int(p.get("realm_index", 0)), 0, 4)] as Array).append(spid)
				rec_by_id[spid] = p
	return _flush_realm_buckets(buckets, rec_by_id)


## Computes relative faction strengths `{sect_id: float}` across active sects in [param db].
static func strengths(
	gd: GameData,
	db: WorldDB,
	active_opt: Variant = null,
	war_sects: Dictionary = {},
	out_war_members: Variant = null,
	sect_realm_counts: Variant = null
) -> Dictionary:
	var c: Dictionary = _cfg(gd)
	var p_r := PackedFloat64Array()
	p_r.resize(c.p_r.size())
	for i in c.p_r.size():
		p_r[i] = float(c.p_r[i])
	var pr_max: int = p_r.size() - 1
	var own := {}
	var collect_war: bool = out_war_members is Dictionary and not war_sects.is_empty()
	var wm: Dictionary = out_war_members as Dictionary if collect_war else {}
	if sect_realm_counts is Dictionary:
		for sid in sect_realm_counts as Dictionary:
			var cnt: Array = (sect_realm_counts as Dictionary)[sid]
			var s_val: float = 0.0
			for rl in mini(cnt.size(), p_r.size()):
				if int(cnt[rl]) > 0:
					s_val += float(int(cnt[rl])) * p_r[rl]
			own[sid] = s_val
		if collect_war:
			for sid in war_sects:
				var wlist: Array = _sorted_war_members(db, str(sid))
				if not wlist.is_empty():
					wm[str(sid)] = wlist
	else:
		for p in db.living_raw():
			if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
				continue
			var sid: String = str(p.get("sect_id", ""))
			if sid != "":
				own[sid] = float(own.get(sid, 0.0)) + p_r[clampi(int(p.get("realm_index", 0)), 0, pr_max)]
				if collect_war and war_sects.has(sid) and not p.has("cast_key"):
					if not wm.has(sid):
						wm[sid] = [p]
					else:
						(wm[sid] as Array).append(p)
		if collect_war:
			for sid in wm:
				var buckets: Array = [[], [], [], [], []]
				var rbi := {}
				for p in wm[sid] as Array:
					var spid: String = str(p.id)
					(buckets[clampi(int(p.get("realm_index", 0)), 0, 4)] as Array).append(spid)
					rbi[spid] = p
				wm[sid] = _flush_realm_buckets(buckets, rbi)
	var active: Array = active_opt as Array if active_opt is Array else _active(db)
	var out := {}
	var m_k: float = float(c.m)
	var vassals_by_lord := {}
	var greats: Array = []
	for s in active:
		var sid: String = str(s.id)
		out[sid] = (1.0 + m_k * float(s.get("levels", {}).get("military", 0))) * float(own.get(sid, 0.0))
		var sk: String = str(s.get("kind", ""))
		if sk == "great":
			greats.append(s)
		elif sk == "minor":
			var lid: String = str(s.get("lord_id", ""))
			if lid != "":
				if not vassals_by_lord.has(lid):
					vassals_by_lord[lid] = [s]
				else:
					(vassals_by_lord[lid] as Array).append(s)
	var lv_k: float = float(c.lv)
	var loy_f: Dictionary = c.loy_f
	for s in greats:
		var sid: String = str(s.id)
		var levy: float = 0.0
		for v in vassals_by_lord.get(sid, []):
			levy += lv_k * float(loy_f.get(str(v.get("loyalty_state", "loyal")), 0.0)) * float(out.get(str(v.id), 0.0))
		out[sid] = float(out[sid]) + levy
	return out


static func _pair_cell(gd: GameData, db: WorldDB, a: Dictionary, b: Dictionary) -> int:
	if str(a.get("kind", "")) != "great" or str(b.get("kind", "")) != "great":
		return -1
	if _adj.is_empty() or _for_db != db.get_instance_id() or not _mat_valid:
		_begin(gd, db)
	var ia: Variant = _great_idx.get(str(a.id))
	var ib: Variant = _great_idx.get(str(b.id))
	return -1 if (ia == null or ib == null) else int(ia) * _great_n + int(ib)


static func _borders(gd: GameData, db: WorldDB, a: Dictionary, b: Dictionary) -> int:
	var cell: int = _pair_cell(gd, db, a, b)
	return _borders_mat[cell] if cell >= 0 else 0


## F7's site friction between great sects [param a] and [param b] (user decision 2026-11-21): round(fr_max · (1 −
## 2^(−V / V_half))), V the base value a season (base output × unit value) of the resource sites in a region either
## holds that borders a region the other holds. The same both ways; 0 for a pair that shares no border or is not two great sects.
static func friction(gd: GameData, db: WorldDB, a: Dictionary, b: Dictionary) -> float:
	var cell: int = _pair_cell(gd, db, a, b)
	return _fr_mat[cell] if cell >= 0 else 0.0


static func _head_trait_sig(db: WorldDB, lid: String) -> String:
	if lid == "":
		return ""
	var head: Dictionary = db.peek_record("people", lid)
	if head.is_empty() or not bool(head.get("alive", false)):
		return "dead"
	var nt_v: Variant = head.get("npc_traits", null)
	if not (nt_v is Dictionary) or (nt_v as Dictionary).is_empty():
		return "alive:empty"
	var ids: Array = NpcTraits.held(head)
	if ids.is_empty():
		return "alive:empty"
	var parts := PackedStringArray()
	parts.resize(ids.size())
	for i in ids.size():
		parts[i] = str(ids[i])
	return "alive:" + "|".join(parts)


## A sect's leader's Sects F15 pulls (NPC Traits), cached across seasons until leader or leader traits change.
static func pulls_of(gd: GameData, db: WorldDB, s: Dictionary) -> Dictionary:
	var sid: String = str(s.get("id", ""))
	var db_id: int = db.get_instance_id()
	if _in_season_db == db_id and _season_pulls.has(sid):
		return _season_pulls[sid] as Dictionary
	var lid: String = str(s.get("leader_id", ""))
	var same_db: bool = _for_db == db_id
	if same_db and _pulls.get(sid) is Array:
		var ca: Array = _pulls[sid]
		if str(ca[0]) == lid:
			var sig: String = _head_trait_sig(db, lid)
			if str(ca[1]) == sig:
				var res_c: Dictionary = ca[2]
				if _in_season_db == db_id:
					_season_pulls[sid] = res_c
				return res_c
	var p := NpcTraits.leader_pulls(gd, db, s) if gd.registry.has_file(NpcTraits.FILE) else {}
	if same_db:
		var sig2: String = _head_trait_sig(db, lid)
		_pulls[sid] = [lid, sig2, p]
	if _in_season_db == db_id:
		_season_pulls[sid] = p
	return p


## F7's target attitude of [param a] toward [param b].
static func attitude_target(gd: GameData, db: WorldDB, a: Dictionary, b: Dictionary, strength: Dictionary) -> float:
	var c: Dictionary = _cfg(gd)
	var aa: String = str(a.get("alignment", ""))
	var ba: String = str(b.get("alignment", ""))
	var opp: bool = (aa == "chinh" and ba == "ma") or (aa == "ma" and ba == "chinh")
	var al: float = float(c.align_same) if aa == ba else (float(c.align_opposed) if opp else 0.0)
	var pact: float = float(c.p_k) if str(a.get("relation", {}).get(str(b.id), "")) == "pact" else 0.0
	var g: float = float(a.get("grudge", {}).get(str(b.id), 0.0))
	var pa: Dictionary = pulls_of(gd, db, a)
	var pb: Dictionary = pulls_of(gd, db, b)
	al *= float(pa.get("alignment_factor", 1.0))
	var bord: int = _borders(gd, db, a, b)
	var bd: Dictionary = pa.get("bias_dir", {})
	var pull: float = (
		float(pb.get("bias_from_all", 0.0))
		+ (float(bd.get("rivals", 0.0)) if bord > 0 else 0.0)
		+ (float(bd.get("opposite", 0.0)) if opp else 0.0)
		+ (float(pb.get("bias_dir", {}).get("from_righteous", 0.0)) if aa == "chinh" else 0.0)
	)
	return (
		al
		+ float(c.b_k) * bord
		+ pact
		+ g
		+ pull
		- _balance_of_power(db, b, strength)
		- friction(gd, db, a, b)
		+ _coalition_attitude_delta(gd, db, a, b)
	)


static func _coalition_attitude_delta(gd: GameData, db: WorldDB, a: Dictionary, b: Dictionary) -> float:
	var aid: String = str(a.get("id", ""))
	var bid: String = str(b.get("id", ""))
	if aid == "" or bid == "" or aid == bid:
		return 0.0
	var coal: Dictionary = DynamicAgesEngine.coalition_terms(db, gd)
	if bool(coal.get("active", false)):
		var heg_id: String = str(coal.get("hegemon_id", ""))
		if heg_id != "":
			if str(a.get("kind", "")) == "great" and bid == heg_id and aid != heg_id:
				return -float(coal.get("coalition_friction", 0.0))
			var top6: Dictionary = coal.get("top6_set", {}) as Dictionary
			if aid != heg_id and bid != heg_id and top6.has(aid) and top6.has(bid):
				var att_a: float = float((a.get("attitude", {}) as Dictionary).get(heg_id, 0.0)) if a.get("attitude") is Dictionary else 0.0
				var att_b: float = float((b.get("attitude", {}) as Dictionary).get(heg_id, 0.0)) if b.get("attitude") is Dictionary else 0.0
				if att_a <= -15.0 and att_b <= -15.0:
					return float(coal.get("coalition_pact_bonus", 15.0))
	# Contested Hegemony (Backlog #1): a long-reigning #1 Great Power draws jealousy friction from
	# rival Great Sects even below the 1.50x threshold; when `war_mult > 1.3` (`cataclysmic_chaos`),
	# anti-monopoly pressure triggers earlier (12y tenure / 1.08 ratio) and adds rival solidarity.
	var r1: Dictionary = DynamicAgesEngine.rank1_info(db)
	var r1_id: String = str(r1.get("rank1_id", ""))
	var r1_ten: int = int(r1.get("tenure_years", 0))
	var r1_ratio: float = float(r1.get("ratio", 1.0))
	var st_war_c: float = StorytellerRules.mult(db, "war_mult", gd)
	var high_chaos: bool = st_war_c > 1.3
	var ten_gate: int = 12 if high_chaos else 25
	var ratio_gate: float = 1.08 if high_chaos else 1.15
	if r1_id != "" and r1_ten >= ten_gate and r1_ratio >= ratio_gate:
		if str(a.get("kind", "")) == "great" and bid == r1_id and aid != r1_id:
			if high_chaos:
				return -clampf(18.0 + float(r1_ten - ten_gate) * 0.45, 18.0, 28.0)
			return -clampf(10.0 + float(r1_ten - 25) * 0.25, 10.0, 18.0)
		if high_chaos and str(a.get("kind", "")) == "great" and str(b.get("kind", "")) == "great" and aid != r1_id and bid != r1_id:
			return 10.0
	return 0.0


static func _balance_of_power(db: WorldDB, b: Dictionary, strength: Dictionary) -> float:
	var did: int = db.get_instance_id()
	if (_in_season_db == did or not _bp.is_empty()) and _for_db == did:
		return float(_bp.get(str(b.id), 0.0))
	return float(_season_bp(db, strength).get(str(b.id), 0.0))


static func _season_bp(db: WorldDB, strength: Dictionary, greats_opt: Variant = null) -> Dictionary:
	var out := {}
	var greats: Array = greats_opt as Array if greats_opt is Array else _greats(db)
	if greats.size() < 2:
		return out
	var top1_id: String = ""
	var top1_s: float = -INF
	var top2_s: float = -INF
	for s in greats:
		var gs: float = float(strength.get(str(s.id), 0.0))
		if gs > top1_s:
			top2_s = top1_s
			top1_s = gs
			top1_id = str(s.id)
		elif gs > top2_s:
			top2_s = gs
	if top2_s > 0.0:
		out[top1_id] = floorf((top1_s / top2_s - 1.0) / 0.10)
	return out


## F7's step from [param a_now] toward [param tgt].
static func attitude_step(gd: GameData, a_now: float, tgt: float, speed: Dictionary = {}) -> float:
	var d: float = tgt - a_now
	if absf(d) < 1e-9:
		return a_now
	var k: float = float(_cfg(gd).k_a) * absf(d) * float(speed.get("hostile" if d < 0.0 else "friendly", 1.0))
	return a_now + signf(d) * minf(5.0, minf(absf(d), maxf(1.0, float(roundi(k)) if k >= 0.0 else 1.0)))


## One season of politics (States' steps 3, 5 and 6). Returns the ids of events logged.
static func season(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	year: int,
	season_i: int,
	game_seed: String,
	sect_realm_counts: Variant = null
) -> Array:
	last_war_deaths = 0
	last_war_dead_recs = []
	last_founded_founders = []
	last_released_player_sect_id = ""
	var news: Array = []
	if not db.has_record("world", WARS):
		return news
	_begin(gd, db)
	_season_key = MapChange.abs_season(year, season_i)
	_seed_s = game_seed
	var active: Array = _active(db)
	var greats: Array = []
	for s in active:
		if str(s.get("kind", "")) == "great":
			greats.append(s)
		var head_id: String = str(s.get("leader_id", ""))
		var head: Dictionary = db.peek_record("people", head_id) if head_id != "" else {}
		if not head.is_empty():
			var nt: Dictionary = head.get("npc_traits", {})
			if not nt.is_empty():
				var had_g: int = (nt.get("gained") as Array).size() if nt.get("gained") is Array else 0
				var had_c: bool = nt.get("coping") is Dictionary and not (nt.get("coping") as Dictionary).is_empty()
				NpcTraits.fade(head, _season_key)
				var now_g: int = (nt.get("gained") as Array).size() if nt.get("gained") is Array else 0
				var now_c: bool = nt.get("coping") is Dictionary and not (nt.get("coping") as Dictionary).is_empty()
				if now_g != had_g or now_c != had_c:
					db.mark_s2_dirty(head_id)
	var wars_rec: Dictionary = db.get_record("world", WARS)
	if not wars_rec.has("last_war_activity_year"):
		wars_rec["last_war_activity_year"] = year
	if year == 1201 and season_i == 0 and not bool(wars_rec.get("y1201_flashpoints_seeded", false)):
		news.append_array(_seed_y1201_opening_flashpoints(gd, db, active, greats, year, season_i, game_seed, wars_rec))
	var pre_war_sects := {}
	for w in wars_rec.get("wars", []):
		pre_war_sects[str(w.a)] = true
		pre_war_sects[str(w.d)] = true
	var pre_war_members := {}
	var strength := strengths(gd, db, active, pre_war_sects, pre_war_members, sect_realm_counts)
	_bp = _season_bp(db, strength, greats)
	_in_season_db = db.get_instance_id()
	_season_pulls = {}
	_set_states(gd, db, active)
	_set_dials(gd, db, strength, active, greats)
	news.append_array(_attitudes(gd, db, strength, year, season_i, active))
	_decay_compact_breach(gd, greats)
	var declared: Array = _declare_wars(gd, db, strength, year, season_i, greats)
	news.append_array(declared)
	if not declared.is_empty():
		for w in wars_rec.get("wars", []):
			for wsid in [str(w.a), str(w.d)]:
				if not pre_war_members.has(wsid):
					var wlist: Array = _sorted_war_members(db, wsid)
					if not wlist.is_empty():
						pre_war_members[wsid] = wlist
	news.append_array(_resolve_wars(gd, db, money, strength, year, season_i, game_seed, pre_war_members))
	if year >= int(_organic_macro_cfg(gd).get("min_year", ORGANIC_MACRO_MIN_YEAR)):
		news.append_array(
			_tick_organic_great_sect_politics(gd, db, money, strength, year, season_i, game_seed, sect_realm_counts)
		)
	news.append_array(_loyalty(gd, db, strength, year, season_i, active, greats))
	if year >= int(_emergent_cfg(gd).get("start_year", EMERGENT_SECT_MIN_YEAR)):
		news.append_array(
			_emergent_minor_politics(gd, db, money, year, season_i, active, greats, sect_realm_counts)
		)
	news.append_array(_found_sects(gd, db, money, year, season_i, game_seed, active, greats))
	var post_active: Array = _active(db)
	tick_fallen_loyalist_drift(gd, db, year, season_i, game_seed, null, post_active)
	_snapshot_hegemony_ranks(gd, db, post_active, strength, _season_key)
	_in_season_db = 0
	_season_pulls = {}
	return news


static func _snapshot_hegemony_ranks(
	gd: GameData, db: WorldDB, active_sects: Array, strength_map: Dictionary, abs_season: int
) -> void:
	if db == null or active_sects.is_empty():
		return
	var prov_counts: Dictionary = {}
	for raw_p in db.all("provinces"):
		if raw_p is Dictionary:
			var h: String = str((raw_p as Dictionary).get("holder", ""))
			if h != "":
				prov_counts[h] = int(prov_counts.get(h, 0)) + 1
	var missing_strength: Array = []
	for s_v in active_sects:
		if s_v is Dictionary and not strength_map.has(str((s_v as Dictionary).get("id", ""))):
			missing_strength.append(s_v)
	var eff_strength: Dictionary = strength_map
	if not missing_strength.is_empty() and gd != null:
		eff_strength = strengths(gd, db, active_sects)
	var rows: Array = []
	for s_v in active_sects:
		if not (s_v is Dictionary):
			continue
		var srec: Dictionary = s_v as Dictionary
		var sid: String = str(srec.get("id", ""))
		if sid == "":
			continue
		var kind_s: String = str(srec.get("kind", "minor"))
		var tier_rank: int = 2 if kind_s == "great" else (1 if kind_s == "minor" else 0)
		rows.append(
			{
				"id": sid,
				"srec": srec,
				"power": snappedf(float(eff_strength.get(sid, 0.0)), 0.1),
				"provinces": int(prov_counts.get(sid, 0)),
				"tier": tier_rank,
				"treasury": snappedf(float(srec.get("treasury", 0.0)), 0.1),
			}
		)
	rows.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if not is_equal_approx(float(a.power), float(b.power)):
				return float(a.power) > float(b.power)
			if int(a.provinces) != int(b.provinces):
				return int(a.provinces) > int(b.provinces)
			if int(a.tier) != int(b.tier):
				return int(a.tier) > int(b.tier)
			if not is_equal_approx(float(a.treasury), float(b.treasury)):
				return float(a.treasury) > float(b.treasury)
			return str(a.id) < str(b.id)
	)
	for i in rows.size():
		var row: Dictionary = rows[i] as Dictionary
		var srec: Dictionary = row.srec as Dictionary
		var cur_r: int = i + 1
		var last_s: int = int(srec.get("_hegemony_rank_season", -999999))
		if last_s != abs_season:
			var old_r: int = int(srec.get("hegemony_rank", 0))
			srec["prev_hegemony_rank"] = old_r
			srec["hegemony_rank"] = cur_r
			srec["_hegemony_rank_season"] = abs_season


static func _found_sects(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	year: int,
	season_i: int,
	game_seed: String,
	active_opt: Variant = null,
	greats_opt: Variant = null
) -> Array:
	var c: Dictionary = _cfg(gd)
	var news: Array = []
	var active: Array = active_opt as Array if active_opt is Array else _active(db)
	var greats: Array = greats_opt as Array if greats_opt is Array else _greats(db)
	var vassal_counts := {}
	for s in active:
		if str(s.get("kind", "")) == "minor" and str(s.get("lord_id", "")) != "":
			var lid: String = str(s.lord_id)
			vassal_counts[lid] = int(vassal_counts.get(lid, 0)) + 1
	for g in greats:
		if int(vassal_counts.get(str(g.id), 0)) >= int(g.get("minor_start", 0)):
			continue
		var r := RandomNumberGenerator.new()
		r.seed = RngUtils.stable_hash("%s:found:%s:%d" % [game_seed, str(g.id), MapChange.abs_season(year, season_i)])
		if r.randf() >= float(c.found_chance):
			continue
		var regions := {}
		for reg in db.all("regions"):
			if str(reg.get("holder", "")) == str(g.id):
				regions[str(reg.id)] = true
		var place_region := {}
		var best_place := {}
		var best_d: float = -1.0
		for p in db.all("places"):
			place_region[str(p.id)] = str(p.get("region_id", ""))
			if (
				not regions.has(str(p.get("region_id", "")))
				or bool(p.get("hidden", false))
				or str(p.get("sect_id", "")) != ""
			):
				continue
			if not str(p.get("kind", "")) in ["village", "town", "peak", "gorge", "forest", "lake", "island"]:
				continue
			var dens: float = LandQi.effective_base_density(p, true)
			if dens > best_d:
				best_d = dens
				best_place = p
		if best_place.is_empty():
			continue
		var founder := {}
		for p in db.living_raw():
			if (
				not bool(p.get("alive", false))
				or bool(p.get("is_player", false))
				or bool(p.get("is_beast", false))
				or str(p.get("sect_id", "")) != ""
			):
				continue
			if (
				int(p.get("realm_index", 0)) < int(c.found_realm_min)
				or not regions.has(str(place_region.get(str(p.get("location_id", "")), "")))
			):
				continue
			if (
				founder.is_empty()
				or int(p.realm_index) > int(founder.realm_index)
				or (int(p.realm_index) == int(founder.realm_index) and str(p.id) < str(founder.id))
			):
				founder = p
		if founder.is_empty():
			continue
		var names: Dictionary = gd.file("world_names")
		var taken := {}
		for s in db.all("sects"):
			taken[str(s.name)] = true
		var nm: String = ""
		for _i in 20:
			nm = "%s %s" % [RngUtils.pick(r, names.sect_first), RngUtils.pick(r, names.sect_suffix)]
			if not taken.has(nm):
				break
		var lv: Dictionary = Dictionary(c.found_levels).duplicate()
		var inv := {}
		var spend := {}
		for tr in SectEconomy.TRACKS:
			inv[tr] = SectEconomy.total_cost(gd, tr, float(lv.get(tr, 0)))
			spend[tr] = 0.0
		var rec := {
			"name": nm,
			"key": "founded_%d_%d_%s" % [year, season_i, str(g.id)],
			"kind": "minor",
			"alignment": str(g.get("alignment", "trung")),
			"specialty": "",
			"hq_place_id": str(best_place.id),
			"region_id": str(best_place.get("region_id", "")),
			"leader_id": str(founder.id),
			"members": [str(founder.id)],
			"status": "active",
			"founded_year": year,
			"levels": lv,
			"invested": inv,
			"spend": spend,
			"treasury": 0.0,
			"lord_id": str(g.id),
			"loyalty": 60.0,
			"loyalty_state": "loyal",
			"attitude": {},
			"grudge": {},
			"relation": {},
			"truce": {},
			"wars": [],
			"dials": Dictionary(gd.file("sects_members").get("default_dials", {})).duplicate(),
		}
		var sid: String = db.add("sects", rec)
		WorldLedgers.record_succession(db, sid, {
			"sect_name": nm,
			"leader_id": str(founder.id),
			"leader_name": str(founder.get("name", founder.id)),
			"start_year": year,
			"start_season": season_i,
			"role": "founder",
			"reign_cause_ref": "sect_founded",
			"skip_close_prev": true,
		})
		money.transfer("npc:%s" % founder.id, "sect:%s" % sid, float(c.found_treasury), "sect_founding")
		founder["sect_id"] = sid
		founder["sect_rank"] = str(gd.world_gen().sects.rank_ladder[-1])
		founder["_sect_transfer_reason"] = "founded_vassal"
		NpcMemories.append_life_ledger_on_record(founder, {
			"y": year,
			"sn": season_i,
			"kind": "sect_elder",
			"other_id": "",
			"other_name": "",
			"place_id": str(best_place.id),
			"sect_id": sid,
			"item_name": "",
			"detail": "succeeded:tong_chu",
			"ev_id": "tong_chu:%s:%d:%d" % [str(founder.id), year, season_i],
		})
		db.put("people", founder)
		last_founded_founders.append(founder)
		best_place["sect_id"] = sid
		best_place["holder"] = sid
		ProvinceBuildings.invalidate_bills(db)
		var f_name: String = str(founder.get("name", founder.id))
		news.append(
			db.log_event(
				year,
				season_i,
				"sect_founded_new",
				"%s lập %s tại %s, quy phục %s." % [f_name, nm, best_place.name, g.name],
				[str(founder.id), sid, str(g.id)],
				[str(best_place.id)],
				[],
				{
					"newsworthy": true,
					"category": "sects",
					"sect_id": sid,
					"text_key": "history.sect_founded_new",
					"text_params": {
						"founder": f_name,
						"sect": nm,
						"place": str(best_place.name),
						"lord": str(g.name),
					},
				}
			)
		)
	return news


static func _set_states(gd: GameData, db: WorldDB, active_opt: Variant = null) -> void:
	var stip: Dictionary = db.get_record(MoneyLedger.TABLE, "m_stipends").get("by_sect", {})
	var rm: float = float(gd.file(WorldEconomy.FILE).money.reserve_mult)
	var collapse_s: int = int(_cfg(gd).collapse_seasons)
	for s in active_opt as Array if active_opt is Array else _active(db):
		var sid: String = str(s.id)
		var st_v: float = float(stip.get(sid, 0.0))
		var tr: float = float(s.get("treasury", 0.0))
		var fell: bool = false
		for k in s.get("track_trouble", {}):
			if int(s.track_trouble[k]) > 0:
				fell = true
				break
		var st: String = "steady"
		if tr < st_v:
			var sf: int = int(s.get("strained_for", 0)) + 1
			s["strained_for"] = sf
			st = "collapsing" if sf >= collapse_s else "strained"
		else:
			s["strained_for"] = 0
			if tr >= rm * (st_v + float(s.get("cash_costs", 0.0))) and not fell:
				st = "thriving"
		s["state"] = st


static func _set_dials(
	gd: GameData, db: WorldDB, strength: Dictionary, active_opt: Variant = null, greats_opt: Variant = null
) -> void:
	var c: Dictionary = _cfg(gd)
	var ck_exp_max: int = clampi(int(_ck_cfg(gd).get("expansion_max", 1)), 0, 4)
	var bold_abs: float = float(c.get("bold_abs_sum", 3))
	var bold_extra: int = int(c.get("bold_extra_step", 1))
	var active: Array = active_opt as Array if active_opt is Array else _active(db)
	var greats: Array = greats_opt as Array if greats_opt is Array else _greats(db)
	var dial_keys := ["tax", "expansion", "openness", "war_readiness", "recruitment"]
	for s in active:
		var is_ck: bool = _is_compact_keeper(s)
		var dials_v: Variant = s.get("dials")
		var dials: Dictionary = dials_v as Dictionary if dials_v is Dictionary else {}
		var st: String = str(s.get("state", "steady"))
		var wv: Variant = s.get("wars")
		var at_war: bool = wv is Array and not (wv as Array).is_empty()
		var feuds: int = 0
		for rk in s.get("relation", {}):
			if s.relation[rk] == "feud":
				feuds += 1
		var needs := [0, 0, 0, feuds, 0]
		if st == "strained" or st == "collapsing":
			needs[0] += 2
			needs[2] -= 1
		elif st == "thriving":
			needs[0] -= 1
		if at_war:
			needs[2] -= 1
			needs[3] += 2
			needs[1] -= 2
		if st == "thriving" and str(s.get("kind", "")) == "great" and not is_ck:
			var sid: String = str(s.id)
			var ss: float = float(strength.get(sid, 0.0))
			var gi_s_v: Variant = _great_idx.get(sid)
			if gi_s_v != null:
				var gi_s_row: int = int(gi_s_v) * _great_n
				for o in greats:
					var oid: String = str(o.id)
					if oid != sid and float(strength.get(oid, 0.0)) * 1.5 < ss:
						var gi_o_v: Variant = _great_idx.get(oid)
						if gi_o_v != null and _borders_mat[gi_s_row + int(gi_o_v)] > 0:
							needs[1] += 1
							break
		var pl: Dictionary = pulls_of(gd, db, s)
		var bold: bool = (
			(bool(pl.get("bold", false)) or float(pl.get("abs_sum", 0.0)) >= bold_abs)
			and not bool(pl.get("never_bold", false))
		)
		var fickle_i: int = -1
		var fickle_v: int = 0
		if bool(pl.get("fickle", false)):
			var fr := RandomNumberGenerator.new()
			fr.seed = RngUtils.stable_hash("fickle:%s:%s:%d" % [_seed_s, str(s.id), _season_key])
			fickle_i = fr.randi() % 5
			fickle_v = fr.randi_range(-1, 1)
		var needs_halved: bool = bool(pl.get("needs_halved", false))
		var pl_dials: Dictionary = pl.get("dials", {})
		var pl_thriving: Dictionary = pl.get("dial_when_thriving", {}) if st == "thriving" else {}
		var dial_bias_v: Variant = s.get("dial_bias", null)
		var dial_bias: Dictionary = dial_bias_v as Dictionary if dial_bias_v is Dictionary else {}
		var expired_bias_keys: Array = []
		var max_step: int = 1 + (bold_extra if bold else 0)
		for di in 5:
			var d: String = dial_keys[di]
			var nd: int = clampi(int(needs[di]), -2, 2)
			if needs_halved:
				nd = int(nd / 2)
			var bias_pull: float = 0.0
			if dial_bias.has(d) and dial_bias[d] is Dictionary:
				var b_entry: Dictionary = dial_bias[d] as Dictionary
				var exp_s: int = int(b_entry.get("expires_season", -1))
				if exp_s < 0 or _season_key < exp_s:
					bias_pull = float(int(b_entry.get("dir", 0)))
				else:
					expired_bias_keys.append(d)
			var pull: float = (
				float(pl_dials.get(d, 0.0))
				+ (float(pl_thriving.get(d, 0.0)) if not pl_thriving.is_empty() else 0.0)
				+ (fickle_v if di == fickle_i else 0)
				+ bias_pull
			)
			var cap_hi: int = ck_exp_max if (is_ck and di == 1) else 4
			var tgt: int = clampi(2 + nd + int(round(pull)), 0, cap_hi)
			var cur: int = int(dials.get(d, 2))
			var nv: int = cur + signi(tgt - cur) * mini(absi(tgt - cur), max_step)
			if is_ck and di == 1:
				nv = mini(nv, ck_exp_max)
			if nv != cur or not dials.has(d):
				dials[d] = nv
		if not expired_bias_keys.is_empty():
			for ek in expired_bias_keys:
				dial_bias.erase(ek)
			if dial_bias.is_empty():
				s.erase("dial_bias")
		if dials_v == null:
			s["dials"] = dials


static func _attitudes(
	gd: GameData, db: WorldDB, _strength: Dictionary, year: int, season_i: int, active_opt: Variant = null
) -> Array:
	var c: Dictionary = _cfg(gd)
	var news: Array = []
	var sects: Array = active_opt as Array if active_opt is Array else _active(db)
	var n: int = sects.size()
	if n == 0:
		return news
	var align_same: float = float(c.align_same)
	var align_opposed: float = float(c.align_opposed)
	var p_k: float = float(c.p_k)
	var b_k: float = float(c.b_k)
	var k_a: float = float(c.k_a)
	var pact_drop: float = float(c.pact_line) - float(c.pact_hysteresis)
	var feud_line: float = float(c.feud_line)
	var feud_end: float = float(c.feud_end)
	if _adj.is_empty() or _for_db != db.get_instance_id() or not _mat_valid:
		_begin(gd, db)
	var v: Dictionary = _extract_sect_vecs(gd, db, sects, true)
	var ids: PackedStringArray = v.ids
	var s_atts: Array = v.s_atts
	var s_rels: Array = v.s_rels

	var st_war_att: float = StorytellerRules.mult(db, "war_mult", gd)
	var war_mult_att: float = st_war_att * DynamicAgesEngine.active_modifier(db, "war_mult", gd)
	var has_custom_war_att: bool = not is_equal_approx(war_mult_att, 1.0)
	var coal_att: Dictionary = DynamicAgesEngine.coalition_terms(db, gd)
	var has_coal_att: bool = bool(coal_att.get("active", false))
	var r1_att: Dictionary = DynamicAgesEngine.rank1_info(db)
	var r1_att_id: String = str(r1_att.get("rank1_id", ""))
	var r1_att_ten: int = int(r1_att.get("tenure_years", 0))
	var r1_att_ratio: float = float(r1_att.get("ratio", 1.0))
	var high_chaos_att: bool = st_war_att > 1.3
	var r1_ten_gate: int = 12 if high_chaos_att else 25
	var r1_ratio_gate: float = 1.08 if high_chaos_att else 1.15
	var has_r1_jealousy: bool = (not has_coal_att) and r1_att_id != "" and r1_att_ten >= r1_ten_gate and r1_att_ratio >= r1_ratio_gate
	var r1_jealousy_pen: float = (
		(clampf(18.0 + float(r1_att_ten - r1_ten_gate) * 0.45, 18.0, 28.0) if high_chaos_att else clampf(10.0 + float(r1_att_ten - 25) * 0.25, 10.0, 18.0))
		if has_r1_jealousy
		else 0.0
	)
	var r1_solidarity_b: float = 10.0 if (has_r1_jealousy and high_chaos_att) else 0.0
	var era_peace_mult: float = DynamicAgesEngine.active_modifier(db, "peace_mult", gd)
	var has_era_peace: bool = not is_equal_approx(era_peace_mult, 1.0)
	var df_att: Dictionary = continental_drama_floor(gd, db, year, db.peek_record("world", WARS))
	var df_tension: float = float(df_att.get("tension_friction", 0.0)) if bool(df_att.get("active", false)) else 0.0
	var has_df_tension: bool = df_tension > 0.0
	if not has_coal_att and not has_r1_jealousy and _WorldSimBackend.is_native_available():
		var spd_friendly_arg: PackedFloat64Array = v.spd_friendly
		if has_era_peace:
			spd_friendly_arg = (v.spd_friendly as PackedFloat64Array).duplicate()
			for si_f in spd_friendly_arg.size():
				spd_friendly_arg[si_f] *= era_peace_mult
		var fr_mat_arg: PackedFloat64Array = _fr_mat
		if has_custom_war_att or has_df_tension:
			fr_mat_arg = _fr_mat.duplicate()
			var holder_is_ck: Dictionary = {}
			if has_df_tension:
				for hs_v in sects:
					var hsd: Dictionary = hs_v as Dictionary
					if _is_compact_keeper(hsd):
						holder_is_ck[int(_great_idx.get(str(hsd.id), -1))] = true
			for gi_a in _great_n:
				for gi_b in _great_n:
					var fidx: int = gi_a * _great_n + gi_b
					if _borders_mat[fidx] <= 0:
						continue
					var fv_m: float = fr_mat_arg[fidx]
					if has_custom_war_att and fv_m != 0.0:
						fv_m *= war_mult_att
					if has_df_tension and not holder_is_ck.has(gi_a) and not holder_is_ck.has(gi_b):
						fv_m += df_tension
					fr_mat_arg[fidx] = fv_m
		var nn: int = n * n
		if _att_mat_buf.size() != nn:
			_att_mat_buf.resize(nn)
		if _rel_mat_buf.size() != nn:
			_rel_mat_buf.resize(nn)
		var has_any_grudge: bool = false
		var has_any_truce: bool = false
		for i in n:
			var s: Dictionary = sects[i]
			if s.get("grudge") is Dictionary and not (s.grudge as Dictionary).is_empty():
				has_any_grudge = true
			if s.get("truce") is Dictionary and not (s.truce as Dictionary).is_empty():
				has_any_truce = true
			var s_att: Dictionary = s_atts[i]
			var s_rel: Dictionary = s_rels[i]
			var row_off: int = i * n
			for j in n:
				if j == i:
					continue
				var oid: String = ids[j]
				var slot: int = row_off + j
				var av: Variant = s_att.get(oid)
				_att_mat_buf[slot] = float(av) if av != null else 0.0
				_rel_mat_buf[slot] = int(_REL_CODE.get(s_rel.get(oid, "peace"), 0))
		var grudge_arg := PackedFloat64Array()
		var truce_arg := PackedInt32Array()
		if has_any_grudge or has_any_truce:
			var id_to_idx := {}
			for i in n:
				id_to_idx[ids[i]] = i
			if has_any_grudge:
				if _grudge_mat_buf.size() != nn:
					_grudge_mat_buf.resize(nn)
				_grudge_mat_buf.fill(0.0)
				for i in n:
					var sg_v: Variant = (sects[i] as Dictionary).get("grudge")
					if sg_v is Dictionary:
						for oid in sg_v as Dictionary:
							if id_to_idx.has(oid):
								_grudge_mat_buf[i * n + int(id_to_idx[oid])] = float((sg_v as Dictionary)[oid])
				grudge_arg = _grudge_mat_buf
			if has_any_truce:
				if _truce_mat_buf.size() != nn:
					_truce_mat_buf.resize(nn)
				_truce_mat_buf.fill(0)
				for i in n:
					var st_v: Variant = (sects[i] as Dictionary).get("truce")
					if st_v is Dictionary:
						for oid in st_v as Dictionary:
							if id_to_idx.has(oid):
								_truce_mat_buf[i * n + int(id_to_idx[oid])] = int((st_v as Dictionary)[oid])
				truce_arg = _truce_mat_buf
		var res: Dictionary = (
			_WorldSimBackend
			. step_sect_attitudes(
				{
					"n": n,
					"g_n": _great_n,
					"align_code": v.align_code,
					"great_gidx": v.great_gidx,
					"align_factors": v.align_factors,
					"bias_all": v.bias_all,
					"bias_rivals": v.bias_rivals,
					"bias_opp": v.bias_opp,
					"bias_from_right": v.bias_from_right,
					"spd_hostile": v.spd_hostile,
					"spd_friendly": spd_friendly_arg,
					"bp_vals": v.bp_vals,
					"pact_lines": v.pact_lines,
					"borders_mat": _borders_mat,
					"fr_mat": fr_mat_arg,
					"att_mat": _att_mat_buf,
					"rel_mat": _rel_mat_buf,
					"grudge_mat": grudge_arg,
					"truce_mat": truce_arg,
					"align_same": align_same,
					"align_opposed": align_opposed,
					"p_k": p_k,
					"b_k": b_k,
					"k_a": k_a,
					"pact_drop": pact_drop,
					"feud_line": feud_line,
					"feud_end": feud_end,
					"grudge_fade": float(c.grudge_fade),
					"is_spring": season_i == 0,
				}
			)
		)
		if not res.is_empty():
			for k in (res.att_changed_i as PackedInt32Array).size():
				(s_atts[res.att_changed_i[k]] as Dictionary)[ids[res.att_changed_j[k]]] = res.att_changed_val[k]
			if season_i == 0 and has_any_grudge:
				var g_fade: float = float(c.grudge_fade)
				for s in sects:
					var sg: Dictionary = s.get("grudge", {})
					for oid in sg.keys():
						sg[oid] = minf(0.0, float(sg[oid]) + g_fade)
			for k in (res.truce_i as PackedInt32Array).size():
				var ii: int = res.truce_i[k]
				var jj: int = res.truce_j[k]
				var left: int = res.truce_left[k]
				(sects[ii] as Dictionary).truce[ids[jj]] = left
				(sects[jj] as Dictionary).truce[ids[ii]] = left
			for k in (res.trans_i as PackedInt32Array).size():
				var ii: int = res.trans_i[k]
				var jj: int = res.trans_j[k]
				var a: Dictionary = sects[ii]
				var b: Dictionary = sects[jj]
				_set_relation(a, b, _REL_NAMES[res.trans_new_rel[k]])
				var nk: int = res.trans_news_kind[k]
				if nk == 1:
					news.append(
						db.log_event(
							year,
							season_i,
							"sect_pact",
							"%s và %s kết minh ước." % [a.name, b.name],
							[ids[ii], ids[jj]],
							[],
							[],
							{
								"newsworthy": true,
								"category": "sects",
								"sect_id": ids[ii],
								"text_key": "history.sect_pact",
								"text_params": {"s1": str(a.name), "s2": str(b.name)},
							}
						)
					)
					var tr_eid_n: String = _emit_treaty_signed(db, a, b, "pact", year, season_i)
					if tr_eid_n != "":
						news.append(tr_eid_n)
				elif nk == 2:
					news.append(
						db.log_event(
							year,
							season_i,
							"sect_feud",
							"%s và %s trở mặt thành thù." % [a.name, b.name],
							[ids[ii], ids[jj]],
							[],
							[],
							{
								"newsworthy": true,
								"category": "sects",
								"sect_id": ids[ii],
								"text_key": "history.sect_feud",
								"text_params": {"s1": str(a.name), "s2": str(b.name)},
							}
						)
					)
			return news

	var coal_heg_id: String = str(coal_att.get("hegemon_id", "")) if has_coal_att else ""
	var coal_fric_pen: float = float(coal_att.get("coalition_friction", 0.0)) if has_coal_att else 0.0
	var coal_pact_b: float = float(coal_att.get("coalition_pact_bonus", 0.0)) if has_coal_att else 0.0
	var coal_top6: Dictionary = (coal_att.get("top6_set", {}) as Dictionary) if has_coal_att else {}
	var threatened_gp := PackedByteArray()
	if has_coal_att and coal_pact_b > 0.0:
		threatened_gp.resize(n)
		threatened_gp.fill(0)
		for ti in n:
			var tid: String = ids[ti]
			if tid != coal_heg_id and coal_top6.has(tid) and float((s_atts[ti] as Dictionary).get(coal_heg_id, 0.0)) <= -15.0:
				threatened_gp[ti] = 1
	for i in n:
		var s: Dictionary = sects[i]
		var ac_i: int = v.align_code[i]
		var af_i: float = v.align_factors[i]
		var br_i: float = v.bias_rivals[i]
		var bo_i: float = v.bias_opp[i]
		var sh_i: float = v.spd_hostile[i]
		var sf_i: float = v.spd_friendly[i] * era_peace_mult
		var gi_i: int = v.great_gidx[i]
		var is_great_i: bool = str(s.get("kind", "")) == "great"
		var gi_row: int = gi_i * _great_n
		var s_rel: Dictionary = s_rels[i]
		var s_grudge: Dictionary = s.get("grudge", {})
		var s_truce: Dictionary = s.get("truce", {})
		var has_truce: bool = not s_truce.is_empty()
		var has_grudge: bool = not s_grudge.is_empty()
		var has_pact: bool = s_rel.values().has("pact")
		var s_att: Dictionary = s_atts[i]
		var al_same_scaled: float = align_same * af_i
		var al_opp_scaled: float = align_opposed * af_i
		for j in n:
			if j == i:
				continue
			var oid: String = ids[j]
			var tgt: float = 0.0
			if not has_truce or int(s_truce.get(oid, 0)) <= 0:
				var ac_j: int = v.align_code[j]
				var al: float = 0.0
				var pull: float = v.bias_all[j] + (v.bias_from_right[j] if ac_i == 0 else 0.0)
				if ac_i == ac_j:
					al = al_same_scaled
				elif (ac_i == 0 and ac_j == 1) or (ac_i == 1 and ac_j == 0):
					al = al_opp_scaled
					pull += bo_i
				var bord: int = 0
				var fric: float = 0.0
				if gi_i >= 0 and v.great_gidx[j] >= 0:
					var mslot: int = gi_row + v.great_gidx[j]
					bord = _borders_mat[mslot]
					if bord > 0:
						pull += br_i
						fric = _fr_mat[mslot] * war_mult_att if has_custom_war_att else _fr_mat[mslot]
						if has_df_tension and not _is_compact_keeper(s) and not _is_compact_keeper(sects[j] as Dictionary):
							fric += df_tension
				var coal_d: float = 0.0
				if has_coal_att:
					if is_great_i and oid == coal_heg_id and ids[i] != coal_heg_id:
						coal_d = -coal_fric_pen
					elif coal_pact_b > 0.0 and threatened_gp[i] == 1 and threatened_gp[j] == 1:
						coal_d = coal_pact_b
				elif has_r1_jealousy and is_great_i:
					if oid == r1_att_id and ids[i] != r1_att_id:
						coal_d = -r1_jealousy_pen
					elif r1_solidarity_b > 0.0 and ids[i] != r1_att_id and oid != r1_att_id and str((sects[j] as Dictionary).get("kind", "")) == "great":
						coal_d = r1_solidarity_b
				tgt = (
					al
					+ b_k * bord
					+ (p_k if (has_pact and s_rel.get(oid) == "pact") else 0.0)
					+ (float(s_grudge.get(oid, 0.0)) if has_grudge else 0.0)
					+ pull
					- v.bp_vals[j]
					- fric
					+ coal_d
				)
			var a_now: float = float(s_att.get(oid, 0.0))
			var d: float = tgt - a_now
			if absf(d) > 1e-9:
				var ad: float = absf(d)
				var stp: float = minf(5.0, minf(ad, maxf(1.0, float(roundi(k_a * ad * (sf_i if d > 0.0 else sh_i))))))
				s_att[oid] = a_now + (stp if d > 0.0 else -stp)
	if season_i == 0:
		var g_fade: float = float(c.grudge_fade)
		for s in sects:
			var sg: Dictionary = s.get("grudge", {})
			for oid in sg.keys():
				sg[oid] = minf(0.0, float(sg[oid]) + g_fade)
	for i in n:
		var a: Dictionary = sects[i]
		var aid: String = ids[i]
		var a_rel: Dictionary = s_rels[i]
		var a_att: Dictionary = s_atts[i]
		var la: float = v.pact_lines[i]
		for j in range(i + 1, n):
			var bid: String = ids[j]
			var rel: String = str(a_rel.get(bid, "peace"))
			if rel == "truce":
				var b: Dictionary = sects[j]
				var left: int = int(a.truce.get(bid, 0)) - 1
				a.truce[bid] = left
				b.truce[aid] = left
				if left <= 0:
					_set_relation(a, b, "peace")
				continue
			if rel == "war":
				continue
			var ab: float = float(a_att.get(bid, 0.0))
			var ba: float = float((s_atts[j] as Dictionary).get(aid, 0.0))
			var line: float = minf(la, v.pact_lines[j])
			var b: Dictionary = sects[j]
			if rel == "peace":
				if ab >= line and ba >= line:
					_set_relation(a, b, "pact")
					news.append(
						db.log_event(
							year,
							season_i,
							"sect_pact",
							"%s và %s kết minh ước." % [a.name, b.name],
							[aid, bid],
							[],
							[],
							{
								"newsworthy": true,
								"category": "sects",
								"sect_id": aid,
								"text_key": "history.sect_pact",
								"text_params": {"s1": str(a.name), "s2": str(b.name)},
							}
						)
					)
					var tr_eid_g: String = _emit_treaty_signed(db, a, b, "pact", year, season_i)
					if tr_eid_g != "":
						news.append(tr_eid_g)
				elif ab <= feud_line or ba <= feud_line:
					_set_relation(a, b, "feud")
					news.append(
						db.log_event(
							year,
							season_i,
							"sect_feud",
							"%s và %s trở mặt thành thù." % [a.name, b.name],
							[aid, bid],
							[],
							[],
							{
								"newsworthy": true,
								"category": "sects",
								"sect_id": aid,
								"text_key": "history.sect_feud",
								"text_params": {"s1": str(a.name), "s2": str(b.name)},
							}
						)
					)
			elif rel == "pact":
				if ab < pact_drop or ba < pact_drop:
					_set_relation(a, b, "peace")
				elif ab <= feud_line or ba <= feud_line:
					_set_relation(a, b, "feud")
					news.append(
						db.log_event(
							year,
							season_i,
							"sect_feud",
							"%s và %s trở mặt thành thù." % [a.name, b.name],
							[aid, bid],
							[],
							[],
							{
								"newsworthy": true,
								"category": "sects",
								"sect_id": aid,
								"text_key": "history.sect_feud",
								"text_params": {"s1": str(a.name), "s2": str(b.name)},
							}
						)
					)
			elif rel == "feud" and ab >= feud_end and ba >= feud_end:
				_set_relation(a, b, "peace")
	return news


static func _ensure_sect_politics_fields(s: Dictionary) -> void:
	if not (s.get("attitude") is Dictionary):
		s["attitude"] = {}
	if not (s.get("grudge") is Dictionary):
		s["grudge"] = {}
	if not (s.get("relation") is Dictionary):
		s["relation"] = {}
	if not (s.get("truce") is Dictionary):
		s["truce"] = {}
	if not (s.get("wars") is Array):
		s["wars"] = []


static func _default_goal_threshold(gkind: String) -> int:
	match gkind:
		"compact_enforce":
			return 36
		"region":
			return 75
		"vassal", "rebellion":
			return 48
		_:
			return 30


## Updates bidirectional diplomatic state between [param sid_a] and [param sid_b].
## Applies [param attitude_delta] (clamped to `[-100, 100]` and floored/capped to stay coherent
## with explicit `"pact"` / `"feud"` transitions), adjusts canonical non-positive `grudge`
## (`grudge_delta > 0` deepens grudge toward `-100.0`; `grudge_delta < 0` clears grudge toward
## `0.0`), and updates `relation` / `truce` unless the pair is currently at `"war"`.
static func set_diplomatic_state(
	db: WorldDB,
	sid_a: String,
	sid_b: String,
	rel: String,
	attitude_delta: float = 0.0,
	grudge_delta: float = 0.0,
	truce_seasons: int = 0,
	year: int = -1,
	season_i: int = -1,
	out_event_ids: Array = []
) -> bool:
	if db == null or sid_a == "" or sid_b == "" or sid_a == sid_b:
		return false
	var sa: Dictionary = db.get_record("sects", sid_a)
	var sb: Dictionary = db.get_record("sects", sid_b)
	if sa.is_empty() or sb.is_empty():
		return false
	if str(sa.get("status", "active")) == "fallen" or str(sb.get("status", "active")) == "fallen":
		return false
	_ensure_sect_politics_fields(sa)
	_ensure_sect_politics_fields(sb)

	var clean_rel: String = rel.strip_edges()
	var cur_rel_a: String = str((sa.relation as Dictionary).get(sid_b, "peace"))
	var cur_rel_b: String = str((sb.relation as Dictionary).get(sid_a, "peace"))
	var at_war: bool = (
		cur_rel_a == "war"
		or cur_rel_b == "war"
		or (sa.wars as Array).has(sid_b)
		or (sb.wars as Array).has(sid_a)
	)

	for pair in [[sa, sid_b], [sb, sid_a]]:
		var srec: Dictionary = pair[0]
		var other_id: String = pair[1]
		var att: Dictionary = srec.attitude as Dictionary
		var next_att: float = clampf(float(att.get(other_id, 0.0)) + attitude_delta, -100.0, 100.0)
		if not at_war:
			if clean_rel == "pact" and attitude_delta >= 0.0:
				next_att = maxf(next_att, 45.0)
			elif clean_rel == "feud" and attitude_delta <= 0.0:
				next_att = minf(next_att, -45.0)
		att[other_id] = next_att
		if not is_zero_approx(grudge_delta):
			var gr: Dictionary = srec.grudge as Dictionary
			# Canonical SectPolitics grudge is non-positive (<= 0.0, lowering F7 target attitude).
			gr[other_id] = clampf(float(gr.get(other_id, 0.0)) - grudge_delta, -100.0, 0.0)

	if not at_war:
		if clean_rel in ["peace", "pact", "feud", "truce"]:
			_set_relation(sa, sb, clean_rel)
			if clean_rel == "truce":
				if truce_seasons > 0:
					sa.truce[sid_b] = truce_seasons
					sb.truce[sid_a] = truce_seasons
			else:
				if (sa.truce as Dictionary).has(sid_b):
					sa.truce[sid_b] = 0
				if (sb.truce as Dictionary).has(sid_a):
					sb.truce[sid_a] = 0
		elif truce_seasons > 0 and cur_rel_a == "truce" and cur_rel_b == "truce":
			sa.truce[sid_b] = truce_seasons
			sb.truce[sid_a] = truce_seasons

	db.put("sects", sa)
	db.put("sects", sb)
	if not at_war and clean_rel in ["pact", "truce"] and clean_rel != cur_rel_a:
		var tr_eid: String = _emit_treaty_signed(db, sa, sb, clean_rel, year, season_i)
		if tr_eid != "":
			out_event_ids.append(tr_eid)
	return true


## Opens a scripted war between [param attacker_sid] and [param defender_sid], ensuring
## `world:w_wars` exists, bumping mutual grudge and hostility, persisting both sects and the
## war record, and returning the created war Dictionary (or `{}` if invalid or already at war).
static func open_scripted_war(
	db: WorldDB, attacker_sid: String, defender_sid: String, goal: Dictionary, year: int, season_i: int
) -> Dictionary:
	if db == null or attacker_sid == "" or defender_sid == "" or attacker_sid == defender_sid:
		return {}
	var sa: Dictionary = db.get_record("sects", attacker_sid)
	var sd: Dictionary = db.get_record("sects", defender_sid)
	if sa.is_empty() or sd.is_empty():
		return {}
	if str(sa.get("status", "active")) == "fallen" or str(sd.get("status", "active")) == "fallen":
		return {}
	_ensure_sect_politics_fields(sa)
	_ensure_sect_politics_fields(sd)

	var rec: Dictionary = db.get_record("world", WARS)
	if rec.is_empty():
		rec = {"id": WARS, "wars": [], "next": 1}
	if not (rec.get("wars") is Array):
		rec["wars"] = []
	if not rec.has("next"):
		rec["next"] = 1

	for w in rec.wars as Array:
		if w is Dictionary:
			var wa: String = str((w as Dictionary).get("a", ""))
			var wd: String = str((w as Dictionary).get("d", ""))
			if (wa == attacker_sid and wd == defender_sid) or (wa == defender_sid and wd == attacker_sid):
				return {}
	if (
		(sa.wars as Array).has(defender_sid)
		or (sd.wars as Array).has(attacker_sid)
		or str((sa.relation as Dictionary).get(defender_sid, "")) == "war"
		or str((sd.relation as Dictionary).get(attacker_sid, "")) == "war"
	):
		return {}

	var safe_goal: Dictionary = goal.duplicate(true) if not goal.is_empty() else {}
	var gkind: String = str(safe_goal.get("kind", "")).strip_edges()
	if gkind == "":
		gkind = "border_clash"
		safe_goal["kind"] = gkind
	if str(safe_goal.get("id", "")).strip_edges() == "":
		safe_goal["id"] = defender_sid
	if str(safe_goal.get("name", "")).strip_edges() == "":
		safe_goal["name"] = str(sd.get("name", defender_sid))
	if int(safe_goal.get("threshold", 0)) <= 0:
		safe_goal["threshold"] = _default_goal_threshold(gkind)

	if (sa.truce as Dictionary).has(defender_sid):
		sa.truce[defender_sid] = 0
	if (sd.truce as Dictionary).has(attacker_sid):
		sd.truce[attacker_sid] = 0

	var war: Dictionary = _open_war(rec, sa, sd, safe_goal, year, season_i, "", db)
	for pair in [[sa, defender_sid], [sd, attacker_sid]]:
		var srec: Dictionary = pair[0]
		var other_id: String = pair[1]
		var gr: Dictionary = srec.grudge as Dictionary
		gr[other_id] = clampf(float(gr.get(other_id, 0.0)) - 15.0, -100.0, 0.0)
		var att: Dictionary = srec.attitude as Dictionary
		att[other_id] = clampf(minf(float(att.get(other_id, 0.0)) - 15.0, -55.0), -100.0, 100.0)

	db.put("world", rec)
	db.put("sects", sa)
	db.put("sects", sd)
	return war


## Closes any active war between [param sid_a] and [param sid_b] in `world:w_wars`, updates both
## sects' `wars`/`relation`/`truce` cleanly, persists all records, archives the concluded war in
## `w_world_ledgers.wars`, emits `sect_war_ended` (and `sect_treaty_signed` for truce/pact), and
## returns `true` if closed.
static func close_scripted_war(
	db: WorldDB,
	sid_a: String,
	sid_b: String,
	end_rel: String = "truce",
	truce_seasons: int = 16,
	year: int = -1,
	season_i: int = -1,
	out_event_ids: Array = []
) -> bool:
	if db == null or sid_a == "" or sid_b == "" or sid_a == sid_b:
		return false
	var wars_rec: Dictionary = db.get_record("world", WARS)
	if wars_rec.is_empty() or not (wars_rec.get("wars") is Array):
		return false

	var matched: Array = []
	var remaining: Array = []
	for w in wars_rec.wars as Array:
		if w is Dictionary:
			var wa: String = str((w as Dictionary).get("a", ""))
			var wd: String = str((w as Dictionary).get("d", ""))
			if (wa == sid_a and wd == sid_b) or (wa == sid_b and wd == sid_a):
				matched.append(w)
				continue
		remaining.append(w)
	if matched.is_empty():
		return false

	var sa: Dictionary = db.get_record("sects", sid_a)
	var sd: Dictionary = db.get_record("sects", sid_b)
	if not sa.is_empty():
		_ensure_sect_politics_fields(sa)
	if not sd.is_empty():
		_ensure_sect_politics_fields(sd)

	var eff_rel: String = end_rel.strip_edges()
	if not (eff_rel in ["peace", "pact", "feud", "truce"]):
		eff_rel = "truce"
	var eff_truce: int = maxi(0, truce_seasons) if eff_rel == "truce" else 0
	var is_treaty: bool = eff_rel in ["truce", "pact"]
	for w in matched:
		var wd: Dictionary = w as Dictionary
		var wa_s: Dictionary = sa if str(wd.get("a", "")) == sid_a else sd
		var wd_s: Dictionary = sd if str(wd.get("a", "")) == sid_a else sa
		_end_war(db, wd, sa, sd, eff_rel, eff_truce)
		var emitted_w: Array = _emit_war_ended_and_treaty(
			db, wd, wa_s, wd_s, year, season_i, eff_rel, eff_rel if is_treaty else "", [], true, is_treaty
		)
		for raw_eid in emitted_w:
			var eid_s: String = str(raw_eid).strip_edges()
			if eid_s != "":
				out_event_ids.append(eid_s)
	if eff_rel == "pact" and not sa.is_empty() and not sd.is_empty():
		sa.attitude[sid_b] = maxf(float((sa.attitude as Dictionary).get(sid_b, 0.0)), 45.0)
		sd.attitude[sid_a] = maxf(float((sd.attitude as Dictionary).get(sid_a, 0.0)), 45.0)

	wars_rec["wars"] = remaining
	db.put("world", wars_rec)
	if not sa.is_empty():
		db.put("sects", sa)
	if not sd.is_empty():
		db.put("sects", sd)
	return true


static func _year_season_from_abs(db: WorldDB, gd: GameData, abs_season: int) -> Vector2i:
	if abs_season >= 0:
		var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4))) if gd != null else 4
		@warning_ignore("integer_division")
		return Vector2i(int(abs_season / spy), posmod(abs_season, spy))
	return _ledger_now_year_season(db, -1, -1)


## Canonical public mutator (`ADR-0017` §2.3, `AC-OG-22`): forces a sect headship transition for [param sid]
## to [param successor_pid] (or auto-selects the next eligible living member when [param successor_pid] is `""`).
## Handles no-successor regency or minor-sect dissolution cleanly, flushes deferred purses before writing people
## records, updates `sect.leader_id`, `sect_rank`, and `WorldLedgers.record_succession()`, and emits `sect_succession`.
static func force_succession(
	db: WorldDB,
	gd: GameData,
	sid: String,
	successor_pid: String,
	abs_season: int,
	cause: String = "divine_succession"
) -> Dictionary:
	var clean_sid: String = sid.strip_edges()
	if db == null or clean_sid == "":
		return {"ok": false, "reason": "invalid_args"}
	var sect: Dictionary = db.get_record("sects", clean_sid)
	if sect.is_empty():
		return {"ok": false, "reason": "unknown_sect", "sect_id": clean_sid}
	if str(sect.get("status", "active")) == "fallen":
		return {"ok": false, "reason": "sect_fallen", "sect_id": clean_sid}

	var ys: Vector2i = _year_season_from_abs(db, gd, abs_season)
	var y: int = ys.x
	var s: int = ys.y
	var prev_leader_id: String = str(sect.get("leader_id", "")).strip_edges()
	var clean_cause: String = cause.strip_edges() if cause.strip_edges() != "" else "divine_succession"
	var clean_succ: String = successor_pid.strip_edges()

	var head_rank: String = "tong_chu"
	if gd != null:
		var wg_sects: Variant = gd.world_gen().get("sects", null)
		if wg_sects is Dictionary and (wg_sects as Dictionary).get("rank_ladder") is Array:
			var lad: Array = Array((wg_sects as Dictionary)["rank_ladder"])
			if not lad.is_empty():
				head_rank = str(lad[-1])

	var resolved_pid: String = ""
	if clean_succ != "":
		if clean_succ == prev_leader_id:
			return {"ok": false, "reason": "already_leader", "sect_id": clean_sid, "leader_id": prev_leader_id}
		var succ_rec: Dictionary = db.peek_record("people", clean_succ)
		if succ_rec.is_empty():
			return {"ok": false, "reason": "unknown_successor", "sect_id": clean_sid, "successor_id": clean_succ}
		if not bool(succ_rec.get("alive", false)):
			return {"ok": false, "reason": "dead_successor", "sect_id": clean_sid, "successor_id": clean_succ}
		if bool(succ_rec.get("is_beast", false)):
			return {"ok": false, "reason": "beast_successor", "sect_id": clean_sid, "successor_id": clean_succ}
		if str(succ_rec.get("sect_id", "")).strip_edges() != clean_sid:
			return {"ok": false, "reason": "not_sect_member", "sect_id": clean_sid, "successor_id": clean_succ}
		resolved_pid = clean_succ
	else:
		var stub := {"id": prev_leader_id, "sect_id": clean_sid, "sect_rank": head_rank}
		if gd != null:
			var is_hered: bool = str(sect.get("marriage_policy", "")).strip_edges().to_lower() == "hereditary_clan"
			resolved_pid = (
				Inheritance._hereditary_clan_successor(db, gd, stub)
				if is_hered
				else Inheritance.sect_successor(db, gd, stub)
			)
		else:
			var best_cand: Dictionary = {}
			for raw_p in db.living_raw():
				if not (raw_p is Dictionary):
					continue
				var p: Dictionary = raw_p as Dictionary
				var pid_c: String = str(p.get("id", ""))
				if (
					not bool(p.get("alive", false))
					or bool(p.get("is_beast", false))
					or bool(p.get("is_player", false))
					or pid_c == prev_leader_id
					or str(p.get("sect_id", "")) != clean_sid
				):
					continue
				if best_cand.is_empty() or int(p.get("realm_index", 0)) > int(best_cand.get("realm_index", 0)):
					best_cand = p
			resolved_pid = str(best_cand.get("id", ""))

	if resolved_pid == "":
		# No eligible successor: check whether any living non-beast members remain in the sect.
		var living_members: int = 0
		for raw_p in db.living_raw():
			if not (raw_p is Dictionary):
				continue
			var p: Dictionary = raw_p as Dictionary
			if (
				bool(p.get("alive", false))
				and not bool(p.get("is_beast", false))
				and str(p.get("sect_id", "")) == clean_sid
			):
				living_members += 1

		if str(sect.get("kind", "")) == "minor" and living_members == 0 and gd != null:
			var money: MoneyLedger = MoneyLedger.new(db) if db.count(WorldEconomy.TABLE) > 0 else null
			var collapse_evs: Array = _collapse_minor_sect(gd, db, money, sect, y, s, clean_cause, _greats(db))
			var succ_eid_col: String = str(collapse_evs[-1]) if not collapse_evs.is_empty() else ""
			return {
				"ok": true,
				"sect_id": clean_sid,
				"prev_leader_id": prev_leader_id,
				"leader_id": "",
				"successor_id": "",
				"outcome": "dissolved",
				"event_id": succ_eid_col,
				"event_ids": collapse_evs,
				"cause": clean_cause,
			}

		if prev_leader_id != "":
			var old_rec_r: Dictionary = db.get_record("people", prev_leader_id)
			if (
				not old_rec_r.is_empty()
				and bool(old_rec_r.get("alive", false))
				and str(old_rec_r.get("sect_id", "")) == clean_sid
			):
				db.sync_purse(prev_leader_id)
				SectMembers.sync_rank_transition(old_rec_r, clean_sid, "truong_lao", "retired_head")
				db.put("people", old_rec_r)
				db.mark_s2_dirty(prev_leader_id)
		sect["leader_id"] = ""
		sect["regency"] = true
		sect.erase("pending_head_succession")
		db.put("sects", sect)
		var reg_eid: String = record_sect_succession_change(
			db, clean_sid, prev_leader_id, "", clean_cause, y, s, true, clean_cause
		)
		return {
			"ok": true,
			"sect_id": clean_sid,
			"prev_leader_id": prev_leader_id,
			"leader_id": "",
			"successor_id": "",
			"outcome": "regency",
			"event_id": reg_eid,
			"event_ids": [reg_eid] if reg_eid != "" else [],
			"cause": clean_cause,
		}

	if prev_leader_id != "" and prev_leader_id != resolved_pid:
		var old_rec: Dictionary = db.get_record("people", prev_leader_id)
		if (
			not old_rec.is_empty()
			and bool(old_rec.get("alive", false))
			and str(old_rec.get("sect_id", "")) == clean_sid
		):
			db.sync_purse(prev_leader_id)
			SectMembers.sync_rank_transition(old_rec, clean_sid, "truong_lao", "retired_head")
			db.put("people", old_rec)
			db.mark_s2_dirty(prev_leader_id)

	var new_rec: Dictionary = db.get_record("people", resolved_pid)
	db.sync_purse(resolved_pid)
	SectMembers.sync_rank_transition(new_rec, clean_sid, head_rank, "")
	db.put("people", new_rec)
	db.mark_s2_dirty(resolved_pid)

	sect["leader_id"] = resolved_pid
	sect.erase("regency")
	sect.erase("pending_head_succession")
	if sect.get("members") is Array and not (sect["members"] as Array).has(resolved_pid):
		(sect["members"] as Array).append(resolved_pid)
	db.put("sects", sect)

	var eid: String = record_sect_succession_change(
		db, clean_sid, prev_leader_id, resolved_pid, clean_cause, y, s, false, clean_cause
	)
	return {
		"ok": true,
		"sect_id": clean_sid,
		"prev_leader_id": prev_leader_id,
		"leader_id": resolved_pid,
		"successor_id": resolved_pid,
		"outcome": "succeeded",
		"event_id": eid,
		"event_ids": [eid] if eid != "" else [],
		"cause": clean_cause,
	}


## Canonical public diplomatic facade (`ADR-0017` §2.3, `AC-OG-22`): strictly delegates `"war"` to
## [method open_scripted_war], exiting an active war to [method close_scripted_war] (+ [method set_diplomatic_state]
## for attitude/grudge floors), and non-war transitions to [method set_diplomatic_state], keeping `world:w_wars`,
## `sect.wars`, `sect.relation`, and `w_world_ledgers.wars` 100% synchronized.
static func set_relation(
	db: WorldDB,
	gd: GameData,
	sid_a: String,
	sid_b: String,
	rel: String,
	abs_season: int,
	opts: Dictionary = {}
) -> Dictionary:
	var a_id: String = sid_a.strip_edges()
	var b_id: String = sid_b.strip_edges()
	var clean_rel: String = rel.strip_edges().to_lower()
	if db == null or a_id == "" or b_id == "" or a_id == b_id:
		return {"ok": false, "reason": "invalid_args"}
	if not (clean_rel in ["war", "peace", "pact", "feud", "truce"]):
		return {"ok": false, "reason": "invalid_relation", "rel": rel}
	var sa: Dictionary = db.get_record("sects", a_id)
	var sb: Dictionary = db.get_record("sects", b_id)
	if sa.is_empty() or sb.is_empty():
		return {"ok": false, "reason": "unknown_sect", "sid_a": a_id, "sid_b": b_id}
	if str(sa.get("status", "active")) == "fallen" or str(sb.get("status", "active")) == "fallen":
		return {"ok": false, "reason": "sect_fallen", "sid_a": a_id, "sid_b": b_id}

	_ensure_sect_politics_fields(sa)
	_ensure_sect_politics_fields(sb)
	var ys: Vector2i = _year_season_from_abs(db, gd, abs_season)
	var y: int = ys.x
	var s: int = ys.y
	var prev_rel: String = str((sa.relation as Dictionary).get(b_id, "peace"))
	var active_war: Dictionary = _find_active_war_record(db, a_id, b_id)
	var currently_at_war: bool = (
		prev_rel == "war"
		or str((sb.relation as Dictionary).get(a_id, "peace")) == "war"
		or (sa.wars as Array).has(b_id)
		or (sb.wars as Array).has(a_id)
		or not active_war.is_empty()
	)
	var truce_seasons: int = int(opts.get("truce_seasons", 16 if clean_rel == "truce" else 0))
	var att_delta: float = float(opts.get("attitude_delta", 0.0))
	var grudge_delta: float = float(opts.get("grudge_delta", 0.0))
	var cause_ref: String = str(opts.get("cause_ref", "")).strip_edges()
	var ev_ids: Array = []

	if clean_rel == "war":
		if currently_at_war:
			return {
				"ok": true,
				"changed": false,
				"sid_a": a_id,
				"sid_b": b_id,
				"prev_rel": prev_rel,
				"rel": "war",
				"war": active_war.duplicate(true),
				"event_ids": [],
			}
		var goal: Dictionary = opts.get("goal", {}) as Dictionary if opts.get("goal") is Dictionary else {}
		var war: Dictionary = open_scripted_war(db, a_id, b_id, goal, y, s)
		if war.is_empty():
			return {"ok": false, "reason": "war_open_failed", "sid_a": a_id, "sid_b": b_id}
		var wid: String = str(war.get("id", ""))
		if cause_ref != "" and wid != "":
			var w_rec: Dictionary = db.get_record("world", WARS)
			for raw_w in Array(w_rec.get("wars", [])):
				if raw_w is Dictionary and str((raw_w as Dictionary).get("id", "")) == wid:
					(raw_w as Dictionary)["cause_ref"] = cause_ref
					break
			db.put("world", w_rec)
			WorldLedgers.record_war(db, {"war_id": wid, "cause_ref": cause_ref})
		var aname: String = str(sa.get("name", a_id))
		var bname: String = str(sb.get("name", b_id))
		var gname: String = str((war.get("goal", {}) as Dictionary).get("name", bname))
		var ord_n: int = maxi(1, int(war.get("war_ordinal", 1)))
		var ev_data := {
			"war": wid,
			"war_ordinal": ord_n,
			"war_ordinal_label": _ordinal_word(ord_n),
			"pair_key": str(war.get("pair_key", _war_pair_key(a_id, b_id))),
			"goal": Dictionary(war.get("goal", {})).duplicate(true),
			"newsworthy": true,
			"category": "sects",
			"sect_id": a_id,
			"sects": [a_id, b_id],
			"text_key": "history.sect_war_declared",
			"text_params": {"s1": aname, "s2": bname, "goal": gname},
		}
		if cause_ref != "":
			ev_data["cause_ref"] = cause_ref
		var war_eid: String = db.log_event(
			y, s, "sect_war", "%s tuyên chiến với %s, nhắm %s." % [aname, bname, gname], [a_id, b_id], [], [], ev_data
		)
		ev_ids.append(war_eid)
		return {
			"ok": true,
			"changed": true,
			"sid_a": a_id,
			"sid_b": b_id,
			"prev_rel": prev_rel,
			"rel": "war",
			"war": war.duplicate(true),
			"event_id": war_eid,
			"event_ids": ev_ids,
		}

	if currently_at_war:
		var closed: bool = close_scripted_war(db, a_id, b_id, clean_rel, truce_seasons, y, s, ev_ids)
		if not closed:
			# Recover gracefully if sect.relation/sect.wars were out of sync with world:w_wars.
			(sa.wars as Array).erase(b_id)
			(sb.wars as Array).erase(a_id)
			_set_relation(sa, sb, clean_rel)
			db.put("sects", sa)
			db.put("sects", sb)
			set_diplomatic_state(db, a_id, b_id, clean_rel, att_delta, grudge_delta, truce_seasons, y, s, ev_ids)
		elif clean_rel == "feud" or not is_zero_approx(att_delta) or not is_zero_approx(grudge_delta):
			set_diplomatic_state(db, a_id, b_id, clean_rel, att_delta, grudge_delta, truce_seasons, y, s, ev_ids)
		if cause_ref != "":
			_stamp_cause_ref_on_events(db, ev_ids, cause_ref)
		return {
			"ok": true,
			"changed": true,
			"sid_a": a_id,
			"sid_b": b_id,
			"prev_rel": "war",
			"rel": clean_rel,
			"war_closed": closed,
			"event_ids": ev_ids,
		}

	var changed: bool = prev_rel != clean_rel or not is_zero_approx(att_delta) or not is_zero_approx(grudge_delta)
	var ok_diplo: bool = set_diplomatic_state(
		db, a_id, b_id, clean_rel, att_delta, grudge_delta, truce_seasons, y, s, ev_ids
	)
	if cause_ref != "" and not ev_ids.is_empty():
		_stamp_cause_ref_on_events(db, ev_ids, cause_ref)
	return {
		"ok": ok_diplo,
		"changed": ok_diplo and changed,
		"sid_a": a_id,
		"sid_b": b_id,
		"prev_rel": prev_rel,
		"rel": clean_rel,
		"event_ids": ev_ids,
	}


static func _stamp_cause_ref_on_events(db: WorldDB, event_ids: Array, cause_ref: String) -> void:
	if db == null or cause_ref == "":
		return
	var is_divine: bool = cause_ref.begins_with("div:")
	for raw_eid in event_ids:
		var eid: String = str(raw_eid).strip_edges()
		if eid == "":
			continue
		var ev: Dictionary = db.get_record("events", eid)
		if ev.is_empty():
			continue
		var data: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
		data["cause_ref"] = cause_ref
		if is_divine:
			data["divine"] = true
		ev["data"] = data
		db.put("events", ev)


## Canonical public mutator (`ADR-0017` §2.3, `AC-OG-22`): validates active vassalage for [param vassal_sid],
## opens a rebellion war against its lord via `_open_war` (syncing `world:w_wars`, `sect.wars`, `sect.relation`,
## and `WorldLedgers.record_war()`), sets `loyalty_state = "rebelling"`, and emits the shipped `vassal_rebellion` event.
static func force_rebellion(
	db: WorldDB, gd: GameData, vassal_sid: String, abs_season: int, opts: Dictionary = {}
) -> Dictionary:
	var vid: String = vassal_sid.strip_edges()
	if db == null or vid == "":
		return {"ok": false, "reason": "invalid_args"}
	var v: Dictionary = db.get_record("sects", vid)
	if v.is_empty():
		return {"ok": false, "reason": "unknown_sect", "vassal_sid": vid}
	if str(v.get("status", "active")) == "fallen":
		return {"ok": false, "reason": "sect_fallen", "vassal_sid": vid}
	var lord_id: String = str(v.get("lord_id", "")).strip_edges()
	if lord_id == "":
		return {"ok": false, "reason": "not_a_vassal", "vassal_sid": vid}
	var lord: Dictionary = db.get_record("sects", lord_id)
	if lord.is_empty() or str(lord.get("status", "active")) == "fallen":
		return {"ok": false, "reason": "unknown_lord", "vassal_sid": vid, "lord_id": lord_id}

	_ensure_sect_politics_fields(v)
	_ensure_sect_politics_fields(lord)
	if (
		(v.wars as Array).has(lord_id)
		or (lord.wars as Array).has(vid)
		or str((v.relation as Dictionary).get(lord_id, "")) == "war"
		or not _find_active_war_record(db, vid, lord_id).is_empty()
	):
		return {"ok": false, "reason": "already_rebelling", "vassal_sid": vid, "lord_id": lord_id}

	var ys: Vector2i = _year_season_from_abs(db, gd, abs_season)
	var y: int = ys.x
	var s: int = ys.y
	var rec: Dictionary = db.get_record("world", WARS)
	if rec.is_empty():
		rec = {"id": WARS, "wars": [], "next": 1}
	if not (rec.get("wars") is Array):
		rec["wars"] = []
	if not rec.has("next"):
		rec["next"] = 1

	var threshold: int = 35
	if gd != null:
		var c: Dictionary = _cfg(gd)
		var gts: Variant = c.get("goal_thresholds", null)
		if gts is Dictionary:
			threshold = maxi(1, int((gts as Dictionary).get("vassal", 35)))

	if (v.truce as Dictionary).has(lord_id):
		v.truce[lord_id] = 0
	if (lord.truce as Dictionary).has(vid):
		lord.truce[vid] = 0

	var cause_ref: String = str(opts.get("cause_ref", "")).strip_edges()
	var vname: String = str(v.get("name", vid))
	var lname: String = str(lord.get("name", lord_id))
	var war: Dictionary = _open_war(
		rec,
		v,
		lord,
		{"kind": "rebellion", "id": vid, "name": vname, "threshold": threshold},
		y,
		s,
		"",
		db
	)
	var wid: String = str(war.get("id", ""))
	if cause_ref != "":
		war["cause_ref"] = cause_ref
		for raw_w in Array(rec.get("wars", [])):
			if raw_w is Dictionary and str((raw_w as Dictionary).get("id", "")) == wid:
				(raw_w as Dictionary)["cause_ref"] = cause_ref
				break
		if wid != "":
			WorldLedgers.record_war(db, {"war_id": wid, "cause_ref": cause_ref})
	v["loyalty"] = 0.0
	v["loyalty_state"] = "rebelling"
	v.grudge[lord_id] = clampf(float((v.grudge as Dictionary).get(lord_id, 0.0)) - 20.0, -100.0, 0.0)
	lord.grudge[vid] = clampf(float((lord.grudge as Dictionary).get(vid, 0.0)) - 20.0, -100.0, 0.0)

	db.put("world", rec)
	db.put("sects", v)
	db.put("sects", lord)

	var reb_ev_data := {
		"war": wid,
		"newsworthy": true,
		"category": "sects",
		"sect_id": vid,
		"sects": [vid, lord_id],
		"text_key": "history.vassal_rebellion",
		"text_params": {"s1": vname, "s2": lname},
	}
	if cause_ref != "":
		reb_ev_data["cause_ref"] = cause_ref
		if cause_ref.begins_with("div:"):
			reb_ev_data["divine"] = true
	var eid: String = db.log_event(
		y,
		s,
		"vassal_rebellion",
		"%s nổi dậy chống %s." % [vname, lname],
		[vid, lord_id],
		[],
		[],
		reb_ev_data
	)
	return {
		"ok": true,
		"vassal_sid": vid,
		"lord_id": lord_id,
		"war": war.duplicate(true),
		"event_id": eid,
	}


## Canonical public mutator (`ADR-0017` §2.3, `AC-OG-22`): clamps vassal loyalty to `[0.0, 100.0]`
## (honoring `observer_mode.json` `interventions.vassal_loyalty_min/max` when present), updates
## `loyalty_state`, persists on the sect record, and returns `{ok, before, after, vassal_sid, loyalty_state}`.
static func set_vassal_loyalty(
	db: WorldDB, gd: GameData, vassal_sid: String, loyalty_0_100: float, abs_season: int = -1
) -> Dictionary:
	var vid: String = vassal_sid.strip_edges()
	if db == null or vid == "" or not is_finite(loyalty_0_100):
		return {"ok": false, "reason": "invalid_args"}
	var v: Dictionary = db.get_record("sects", vid)
	if v.is_empty():
		return {"ok": false, "reason": "unknown_sect", "vassal_sid": vid}
	if str(v.get("status", "active")) == "fallen":
		return {"ok": false, "reason": "sect_fallen", "vassal_sid": vid}
	var lord_id: String = str(v.get("lord_id", "")).strip_edges()
	if lord_id == "":
		return {"ok": false, "reason": "not_a_vassal", "vassal_sid": vid}

	var lo: float = 0.0
	var hi: float = 100.0
	if gd != null and gd.registry != null and gd.registry.has_file("observer_mode"):
		var iv: Variant = gd.file("observer_mode").get("interventions", null)
		if iv is Dictionary:
			lo = float((iv as Dictionary).get("vassal_loyalty_min", 0.0))
			hi = float((iv as Dictionary).get("vassal_loyalty_max", 100.0))
	var before: float = float(v.get("loyalty", 50.0))
	var after: float = clampf(loyalty_0_100, lo, hi)
	v["loyalty"] = after
	if str(v.get("loyalty_state", "")) != "rebelling" or not is_sect_at_war(db, vid):
		if gd != null:
			v["loyalty_state"] = loyalty_state(gd, after, true)
		else:
			v["loyalty_state"] = "loyal" if after >= 50.0 else ("restless" if after >= 25.0 else "defiant")
	db.put("sects", v)
	return {
		"ok": true,
		"vassal_sid": vid,
		"lord_id": lord_id,
		"before": before,
		"after": after,
		"loyalty_state": str(v.get("loyalty_state", "")),
		"abs_season": abs_season,
	}


static func _set_relation(a: Dictionary, b: Dictionary, rel: String) -> void:
	a.relation[str(b.id)] = rel
	b.relation[str(a.id)] = rel


static func _war_pair_key(aid: String, bid: String) -> String:
	return "%s|%s" % [aid, bid] if aid <= bid else "%s|%s" % [bid, aid]


static func _ordinal_word(n: int) -> String:
	match n:
		1:
			return "First"
		2:
			return "Second"
		3:
			return "Third"
		4:
			return "Fourth"
		5:
			return "Fifth"
		_:
			var mod100: int = n % 100
			if mod100 >= 11 and mod100 <= 13:
				return "%dth" % n
			match n % 10:
				1:
					return "%dst" % n
				2:
					return "%dnd" % n
				3:
					return "%drd" % n
				_:
					return "%dth" % n


## Pure read helper: returns per-pair war count and weariness-truce exhaustion count stored on `w_wars`.
static func pair_war_memory(db: WorldDB, aid: String, bid: String) -> Dictionary:
	var pk: String = _war_pair_key(aid, bid)
	if db == null or aid == "" or bid == "":
		return {"pair_key": pk, "war_count": 0, "truce_count": 0}
	var rec: Dictionary = db.peek_record("world", WARS)
	var wc: Dictionary = Dictionary(rec.get("war_count", {}))
	var tc: Dictionary = Dictionary(rec.get("truce_count", {}))
	return {
		"pair_key": pk,
		"war_count": int(wc.get(pk, 0)),
		"truce_count": int(tc.get(pk, 0)),
	}


static func _open_war(
	rec: Dictionary,
	a: Dictionary,
	d: Dictionary,
	goal: Dictionary,
	year: int,
	season_i: int,
	backer_id: String = "",
	db: WorldDB = null
) -> Dictionary:
	var aid: String = str(a.id)
	var did: String = str(d.id)
	var pair_key: String = _war_pair_key(aid, did)
	if not (rec.get("war_count") is Dictionary):
		rec["war_count"] = {}
	var wc: Dictionary = rec["war_count"] as Dictionary
	var ordinal: int = int(wc.get(pair_key, 0)) + 1
	wc[pair_key] = ordinal
	var war := {
		"id": "war%d" % int(rec.next),
		"a": aid,
		"d": did,
		"goal": goal,
		"ws": 0,
		"w_a": 0.0,
		"w_d": 0.0,
		"seasons": 0,
		"casualties": 0,
		"began": [year, season_i],
		"pair_key": pair_key,
		"war_ordinal": ordinal,
	}
	if backer_id != "" or str(goal.get("kind", "")) == "rebellion":
		war["backer"] = backer_id
	rec.next = int(rec.next) + 1
	rec.wars.append(war)
	rec["last_war_activity_year"] = year
	a.wars.append(did)
	d.wars.append(aid)
	_set_relation(a, d, "war")
	if db != null:
		_record_war_started_ledger(db, war, a, d, year, season_i)
	return war


static func _ledger_now_year_season(db: WorldDB, year: int, season_i: int) -> Vector2i:
	if year >= 0 and season_i >= 0:
		return Vector2i(year, season_i)
	var abs_s: int = Ties.now(db) if db != null else 0
	if abs_s > 0:
		@warning_ignore("integer_division")
		return Vector2i(int(abs_s / 4), abs_s % 4)
	return Vector2i(maxi(0, year), maxi(0, season_i))


static func _war_commanders(a: Dictionary, d: Dictionary) -> Array:
	var out: Array = []
	for s in [a, d]:
		if s.is_empty():
			continue
		var lid: String = str(s.get("leader_id", "")).strip_edges()
		if lid != "" and not out.has(lid):
			out.append(lid)
	return out


static func _record_war_started_ledger(
	db: WorldDB, war: Dictionary, a: Dictionary, d: Dictionary, year: int, season_i: int
) -> void:
	if db == null or war.is_empty():
		return
	var wid: String = str(war.get("id", "")).strip_edges()
	var aid: String = str(a.get("id", war.get("a", ""))).strip_edges()
	var did: String = str(d.get("id", war.get("d", ""))).strip_edges()
	var gkind: String = str((war.get("goal", {}) as Dictionary).get("kind", "")) if war.get("goal") is Dictionary else ""
	WorldLedgers.record_war(db, {
		"war_id": wid,
		"source_id": "w_wars:" + wid if wid != "" else "",
		"attacker_id": aid,
		"defender_id": did,
		"attacker_name": str(a.get("name", aid)),
		"defender_name": str(d.get("name", did)),
		"war_ordinal": maxi(1, int(war.get("war_ordinal", 1))),
		"start_year": year,
		"start_season": season_i,
		"status": "active",
		"commanders": _war_commanders(a, d),
		"cause_ref": gkind,
	})


static func _emit_war_ended_and_treaty(
	db: WorldDB,
	war: Dictionary,
	a: Dictionary,
	d: Dictionary,
	year: int,
	season_i: int,
	outcome: String,
	treaty_kind: String,
	transferred_places: Array = [],
	emit_ended: bool = true,
	emit_treaty: bool = false
) -> Array:
	var emitted: Array = []
	if db == null:
		return emitted
	var ys: Vector2i = _ledger_now_year_season(db, year, season_i)
	var y: int = ys.x
	var s: int = ys.y
	var wid: String = str(war.get("id", "")).strip_edges()
	var aid: String = str(a.get("id", war.get("a", ""))).strip_edges()
	var did: String = str(d.get("id", war.get("d", ""))).strip_edges()
	var aname: String = str(a.get("name", aid)) if not a.is_empty() else aid
	var dname: String = str(d.get("name", did)) if not d.is_empty() else did
	var began: Array = Array(war.get("began", []))
	var sy: int = int(began[0]) if began.size() >= 1 else y
	var ss: int = int(began[1]) if began.size() >= 2 else s
	var sects_arr: Array = []
	if aid != "":
		sects_arr.append(aid)
	if did != "" and not sects_arr.has(did):
		sects_arr.append(did)
	var places_arr: Array = []
	for pv in transferred_places:
		var ps: String = str(pv).strip_edges()
		if ps != "" and not places_arr.has(ps):
			places_arr.append(ps)
	var out_clean: String = outcome.strip_edges()
	var tr_clean: String = treaty_kind.strip_edges()
	WorldLedgers.record_war(db, {
		"war_id": wid,
		"source_id": "w_wars:" + wid if wid != "" else "",
		"attacker_id": aid,
		"defender_id": did,
		"attacker_name": aname,
		"defender_name": dname,
		"war_ordinal": maxi(1, int(war.get("war_ordinal", 1))),
		"start_year": sy,
		"start_season": ss,
		"end_year": y,
		"end_season": s,
		"status": "ended",
		"outcome": out_clean,
		"treaty_kind": tr_clean,
		"casualties": maxi(0, int(war.get("casualties", 0))),
		"commanders": _war_commanders(a, d),
		"transferred_places": places_arr,
	})
	if emit_ended and not sects_arr.is_empty():
		emitted.append(
			db.log_event(
				y,
				s,
				"sect_war_ended",
				"Chiến tranh giữa %s và %s kết thúc (%s)." % [aname, dname, out_clean],
				sects_arr.duplicate(),
				places_arr.duplicate(),
				[],
				{
					"newsworthy": true,
					"category": "sects",
					"sect_id": aid,
					"sects": sects_arr.duplicate(),
					"places": places_arr.duplicate(),
					"war_id": wid,
					"year": y,
					"season": s,
					"outcome": out_clean,
					"treaty_kind": tr_clean,
				}
			)
		)
	if emit_treaty and tr_clean != "" and not sects_arr.is_empty():
		emitted.append(
			db.log_event(
				y,
				s,
				"sect_treaty_signed",
				"%s và %s ký kết hòa ước (%s)." % [aname, dname, tr_clean],
				sects_arr.duplicate(),
				places_arr.duplicate(),
				[],
				{
					"newsworthy": true,
					"category": "sects",
					"sect_id": aid,
					"sects": sects_arr.duplicate(),
					"places": places_arr.duplicate(),
					"war_id": wid,
					"year": y,
					"season": s,
					"outcome": out_clean if out_clean != "" else tr_clean,
					"treaty_kind": tr_clean,
				}
			)
		)
	return emitted


static func _emit_treaty_signed(
	db: WorldDB, a: Dictionary, b: Dictionary, treaty_kind: String, year: int, season_i: int, war_id: String = ""
) -> String:
	if db == null or a.is_empty() or b.is_empty():
		return ""
	var ys: Vector2i = _ledger_now_year_season(db, year, season_i)
	var y: int = ys.x
	var s: int = ys.y
	var aid: String = str(a.get("id", "")).strip_edges()
	var bid: String = str(b.get("id", "")).strip_edges()
	if aid == "" or bid == "":
		return ""
	var aname: String = str(a.get("name", aid))
	var bname: String = str(b.get("name", bid))
	var tr_clean: String = treaty_kind.strip_edges()
	if war_id != "":
		WorldLedgers.record_war(db, {
			"war_id": war_id,
			"treaty_kind": tr_clean,
			"end_year": y,
			"end_season": s,
		})
	return db.log_event(
		y,
		s,
		"sect_treaty_signed",
		"%s và %s ký kết hiệp ước (%s)." % [aname, bname, tr_clean],
		[aid, bid],
		[],
		[],
		{
			"newsworthy": true,
			"category": "sects",
			"sect_id": aid,
			"sects": [aid, bid],
			"places": [],
			"war_id": war_id,
			"year": y,
			"season": s,
			"outcome": tr_clean,
			"treaty_kind": tr_clean,
		}
	)


## Records a sect headship transition or sect dissolution closure in `w_world_ledgers.dynasties`
## and emits the canonical `sect_succession` chronicle event for Observer Mode Auto-Pause.
static func record_sect_succession_change(
	db: WorldDB,
	sect_id: String,
	prev_leader_id: String,
	new_leader_id: String,
	cause: String,
	year: int,
	season_i: int,
	close_only: bool = false,
	cause_ref: String = ""
) -> String:
	if db == null:
		return ""
	var sid: String = sect_id.strip_edges()
	if sid == "":
		return ""
	var ys: Vector2i = _ledger_now_year_season(db, year, season_i)
	var y: int = ys.x
	var s: int = ys.y
	var srec: Dictionary = db.peek_record("sects", sid)
	var sname: String = str(srec.get("name", sid))
	var prev_id: String = prev_leader_id.strip_edges()
	var new_id: String = new_leader_id.strip_edges()
	var cause_clean: String = cause.strip_edges() if cause.strip_edges() != "" else "succession"
	var cref: String = cause_ref.strip_edges() if cause_ref.strip_edges() != "" else cause_clean
	if prev_id != "":
		db.set_person_flag_raw(prev_id, "has_ledger_or_biography_milestone", true)
	if close_only or new_id == "":
		var close_entry: Dictionary = {
			"sect_name": sname,
			"close_only": true,
			"end_year": y,
			"end_season": s,
			"end_reason": cause_clean,
			"prev_end_reason": cause_clean,
			"reign_cause_ref": cref,
		}
		if prev_id != "":
			close_entry["leader_id"] = prev_id
			close_entry["start_year"] = int(srec.get("founded_year", y))
			close_entry["start_season"] = 0
		WorldLedgers.record_succession(db, sid, close_entry)
	else:
		WorldLedgers.record_succession(db, sid, {
			"sect_name": sname,
			"leader_id": new_id,
			"start_year": y,
			"start_season": s,
			"prev_end_reason": cause_clean,
			"reign_cause_ref": cref,
		})
		var new_lrec: Dictionary = db.get_record("people", new_id)
		if not new_lrec.is_empty():
			NpcMemories.append_life_ledger_on_record(new_lrec, {
				"y": y,
				"sn": s,
				"kind": "sect_elder",
				"other_id": prev_id if prev_id != new_id else "",
				"other_name": "",
				"place_id": str(new_lrec.get("location_id", "")),
				"sect_id": sid,
				"item_name": "",
				"detail": "succeeded:tong_chu",
				"ev_id": "tong_chu:%s:%d:%d" % [new_id, y, s],
			})
			db.put("people", new_lrec)
	var ppl: Array = []
	if new_id != "":
		ppl.append(new_id)
	if prev_id != "" and not ppl.has(prev_id):
		ppl.append(prev_id)
	var txt: String = ""
	if new_id != "":
		var new_name: String = str(db.peek_record("people", new_id).get("name", new_id))
		txt = "%s kế vị chưởng môn %s (%s)." % [new_name, sname, cause_clean]
	elif close_only:
		txt = "%s chấm dứt truyền thừa chưởng môn (%s)." % [sname, cause_clean]
	else:
		txt = "%s khuyết vị chưởng môn (%s)." % [sname, cause_clean]
	return db.log_event(
		y,
		s,
		"sect_succession",
		txt,
		ppl.duplicate(),
		[],
		[],
		{
			"newsworthy": true,
			"category": "sects",
			"sect_id": sid,
			"sects": [sid],
			"people": ppl.duplicate(),
			"prev_leader_id": prev_id,
			"new_leader_id": new_id,
			"cause": cause_clean,
			"year": y,
			"season": s,
		}
	)


static func _pact_strength(o: Dictionary, attacker_id: String, greats: Array, strength: Dictionary) -> float:
	var oid: String = str(o.id)
	var so: float = float(strength.get(oid, 0.0))
	var orel: Dictionary = o.get("relation", {})
	for p in greats:
		var pid: String = str(p.id)
		if pid != oid and pid != attacker_id and str(orel.get(pid, "")) == "pact":
			so += float(strength.get(pid, 0.0))
	return so


static func _decay_compact_breach(gd: GameData, greats: Array) -> void:
	var decay: float = maxf(0.0, float(_ck_cfg(gd).get("breach_decay_peace", 0.0)))
	if decay <= 0.0:
		return
	for s in greats:
		var br: float = float(s.get("compact_breach", 0.0))
		if br > 0.0 and not (s.get("wars") is Array and not (s.wars as Array).is_empty()):
			s["compact_breach"] = maxf(0.0, br - decay)


static func _maybe_compact_enforce(
	gd: GameData,
	db: WorldDB,
	rec: Dictionary,
	keeper: Dictionary,
	greats: Array,
	strength: Dictionary,
	year: int,
	season_i: int
) -> Array:
	var st: String = str(keeper.get("state", "steady"))
	if st != "thriving" and st != "steady":
		return []
	var ck_cfg: Dictionary = _ck_cfg(gd)
	var intervene_breach: float = float(ck_cfg.get("compact_intervene_breach", 2.0))
	var active_ws_min: int = int(ck_cfg.get("compact_intervene_active_ws", 15))
	var intervene_odds: float = float(ck_cfg.get("compact_intervene_odds", 1.15))
	var enforce_thr: int = maxi(1, int(ck_cfg.get("compact_enforce_threshold", 36)))
	var kid: String = str(keeper.id)
	var sk: float = float(strength.get(kid, 0.0))
	if sk <= 0.0:
		return []
	var great_set := {}
	for g in greats:
		great_set[str(g.id)] = true
	var active_conquerors := {}
	for w in rec.get("wars", []):
		if (
			bool(w.get("_forced_truce", false))
			or not (str(w.get("goal", {}).get("kind", "")) in ["site", "vassal", "region"])
		):
			continue
		var wa: String = str(w.a)
		var wd: String = str(w.d)
		if (
			great_set.has(wa)
			and great_set.has(wd)
			and float(strength.get(wd, 0.0)) < float(strength.get(wa, 0.0))
			and int(w.get("ws", 0)) >= active_ws_min
		):
			active_conquerors[wa] = true
	var best := {}
	var best_breach: float = -1.0
	var best_act: bool = false
	var best_so: float = INF
	var k_rel: Dictionary = keeper.get("relation", {})
	for o in greats:
		var oid: String = str(o.id)
		if oid == kid or _is_compact_keeper(o):
			continue
		if (
			str(k_rel.get(oid, "peace")) in ["war", "truce"]
			or str(o.get("relation", {}).get(kid, "peace")) in ["war", "truce"]
		):
			continue
		var br: float = float(o.get("compact_breach", 0.0))
		var is_act: bool = active_conquerors.has(oid)
		if br < intervene_breach and not is_act:
			continue
		var so: float = _pact_strength(o, kid, greats, strength)
		if sk / maxf(so, 1e-9) < intervene_odds:
			continue
		var better: bool = (
			best.is_empty()
			or br > best_breach + 1e-9
			or (
				absf(br - best_breach) <= 1e-9
				and (
					(is_act and not best_act)
					or (
						is_act == best_act
						and (so < best_so - 1e-9 or (absf(so - best_so) <= 1e-9 and oid < str(best.id)))
					)
				)
			)
		)
		if better:
			best = o
			best_breach = br
			best_act = is_act
			best_so = so
	if best.is_empty():
		return []
	var goal := {"kind": "compact_enforce", "id": str(best.id), "name": str(best.name), "threshold": enforce_thr}
	var war: Dictionary = _open_war(rec, keeper, best, goal, year, season_i, "", db)
	var ord_c: int = int(war.get("war_ordinal", 1))
	return [
		db.log_event(
			year,
			season_i,
			"sect_war",
			"%s xuất quân trừng phạt %s để giữ minh ước." % [keeper.name, best.name],
			[kid, str(best.id)],
			[],
			[],
			{
				"war": war.id,
				"war_ordinal": ord_c,
				"war_ordinal_label": _ordinal_word(ord_c),
				"goal": goal,
				"newsworthy": true,
				"category": "sects",
				"sect_id": kid,
				"text_key": "history.sect_war_compact_enforce",
				"text_params": {
					"s1": str(keeper.name),
					"s2": str(best.name),
					"war_ordinal": ord_c,
					"war_ordinal_label": _ordinal_word(ord_c),
				},
			}
		)
	]


## Adjusts required war-declaration strength ratio [param pair_odds] by Storyteller `war_mult`.
## Strictly returns [param pair_odds] verbatim at `1.0x`; higher `war_mult` lowers required odds
## (more aggressive wars), while lower `war_mult` raises required odds (more peaceful).
static func effective_war_odds(pair_odds: float, war_mult: float) -> float:
	if is_equal_approx(war_mult, 1.0):
		return pair_odds
	return maxf(0.45, pair_odds / maxf(0.25, war_mult))


static func _declare_wars(
	gd: GameData, db: WorldDB, strength: Dictionary, year: int, season_i: int, greats_opt: Variant = null
) -> Array:
	var c: Dictionary = _cfg(gd)
	var ck_cfg: Dictionary = _ck_cfg(gd)
	var no_conq: bool = bool(ck_cfg.get("no_conquest_wars", true))
	var breach_decl: float = maxf(0.0, float(ck_cfg.get("breach_on_declare_weaker", 1.0)))
	var st_war_only: float = StorytellerRules.mult(db, "war_mult", gd)
	var war_mult: float = st_war_only * DynamicAgesEngine.active_modifier(db, "war_mult", gd)
	var has_custom_war: bool = not is_equal_approx(war_mult, 1.0)
	var min_readiness: int = int(c.war_readiness_min)
	if st_war_only <= 0.65:
		min_readiness = maxi(min_readiness, int(c.war_readiness_min) + 1)
	elif has_custom_war and war_mult >= 1.5:
		min_readiness = maxi(0, min_readiness - 1)
	var news: Array = []
	var rec: Dictionary = db.get_record("world", WARS)
	var df: Dictionary = continental_drama_floor(gd, db, year, rec)
	var df_active: bool = bool(df.get("active", false))
	var df_odds_disc: float = float(df.get("odds_discount", 0.0)) if df_active else 0.0
	if df_active and float(df.get("t", 0.0)) >= float(df.get("readiness_relief_t", 0.35)):
		min_readiness = mini(min_readiness, maxi(1, int(c.war_readiness_min) - 1))
	var greats: Array = greats_opt as Array if greats_opt is Array else _greats(db)
	for s in greats:
		if (
			(s.get("wars") is Array and not (s.wars as Array).is_empty())
			or str(s.get("state", "steady")) in ["strained", "collapsing"]
		):
			continue
		if _is_compact_keeper(s):
			news.append_array(_maybe_compact_enforce(gd, db, rec, s, greats, strength, year, season_i))
			if no_conq or (s.get("wars") is Array and not (s.wars as Array).is_empty()):
				continue
		if int(s.dials.get("war_readiness", 2)) < min_readiness:
			continue
		var base_odds: float = float(pulls_of(gd, db, s).get("war_odds", c.war_odds))
		var odds: float = maxf(
			float(c.war_odds_min),
			base_odds - float(c.war_odds_step) * maxf(0.0, float(s.dials.get("expansion", 2)) - 2.0)
		)
		var best := {}
		var best_s: float = INF
		var sid: String = str(s.id)
		var ss: float = float(strength.get(sid, 0.0))
		var exh_mult: float = maxf(0.0, float(c.get("war_exhaustion_mult", 0.12)))
		var truce_counts: Dictionary = Dictionary(rec.get("truce_count", {}))
		var war_counts: Dictionary = Dictionary(rec.get("war_count", {}))
		for o in greats:
			var oid: String = str(o.id)
			if str(s.relation.get(oid, "")) != "feud" or _borders(gd, db, s, o) == 0:
				continue
			var pk: String = _war_pair_key(sid, oid)
			var prior_truces: int = int(truce_counts.get(pk, 0))
			var pair_odds: float = odds * (1.0 + float(prior_truces) * exh_mult)
			if has_custom_war:
				pair_odds = effective_war_odds(pair_odds, war_mult)
			if df_odds_disc > 0.0:
				pair_odds = maxf(0.72, pair_odds * (1.0 - df_odds_disc))
			var so: float = _pact_strength(o, sid, greats, strength)
			if ss / maxf(so, 1e-9) >= pair_odds and so < best_s:
				best_s = so
				best = o
		if best.is_empty():
			continue
		var best_pk: String = _war_pair_key(sid, str(best.id))
		var prior_wars: int = int(war_counts.get(best_pk, 0))
		var goal := _goal(gd, db, s, best, strength, prior_wars)
		if goal.is_empty():
			continue
		var war: Dictionary = _open_war(rec, s, best, goal, year, season_i, "", db)
		var ordinal: int = int(war.get("war_ordinal", 1))
		if (
			breach_decl > 0.0
			and str(goal.kind) in ["site", "vassal", "region"]
			and float(strength.get(str(best.id), 0.0)) < ss
		):
			s["compact_breach"] = float(s.get("compact_breach", 0.0)) + breach_decl
		news.append(
			db.log_event(
				year,
				season_i,
				"sect_war",
				"%s tuyên chiến với %s, nhắm %s." % [s.name, best.name, str(goal.name)],
				[sid, str(best.id)],
				[],
				[],
				{
					"war": war.id,
					"war_ordinal": ordinal,
					"war_ordinal_label": _ordinal_word(ordinal),
					"pair_key": best_pk,
					"goal": goal,
					"newsworthy": true,
					"category": "sects",
					"sect_id": sid,
					"text_key": "history.sect_war_declared",
					"text_params": {
						"s1": str(s.name),
						"s2": str(best.name),
						"goal": str(goal.name),
						"war_ordinal": ordinal,
						"war_ordinal_label": _ordinal_word(ordinal),
					},
				}
			)
		)
	return news


static func _goal(
	gd: GameData, db: WorldDB, a: Dictionary, d: Dictionary, strength: Dictionary, prior_wars: int = 0
) -> Dictionary:
	var c: Dictionary = _cfg(gd)
	var exp_d: int = int(a.dials.get("expansion", 2))
	var border := _border_regions(gd, db, a, d)
	if (exp_d >= 3 or (prior_wars >= 1 and exp_d >= 2)) and not border.is_empty():
		var seat_rid: String = str(d.get("region_id", ""))
		for rid in border:
			if rid != seat_rid or float(strength.get(str(d.id), 0.0)) < 0.65 * float(d.get("s0", 0.0)):
				return {
					"kind": "region",
					"id": rid,
					"name": str(db.get_record("regions", rid).name),
					"threshold": int(c.goal_thresholds.region)
				}
	if exp_d >= 2 or prior_wars >= 1:
		for v in SectEconomy.vassals(db, d):
			if border.has(str(v.get("region_id", ""))):
				return {
					"kind": "vassal", "id": str(v.id), "name": str(v.name), "threshold": int(c.goal_thresholds.vassal)
				}
	var best := {}
	var best_v: float = -1.0
	var unit: Dictionary = gd.file(MapProduction.DATA_FILE).unit_value
	for p in db.all("places"):
		if not border.has(str(p.get("region_id", ""))) or str(p.get("holder", "")) != str(d.id) or not p.has("site"):
			continue
		var val: float = float(p.site.get("last_output", 0.0)) * float(unit.get(str(p.site.get("resource", "")), 1))
		if val > best_v:
			best_v = val
			best = p
	return (
		{}
		if best.is_empty()
		else {"kind": "site", "id": str(best.id), "name": str(best.name), "threshold": int(c.goal_thresholds.site)}
	)


static func _border_regions(gd: GameData, db: WorldDB, a: Dictionary, d: Dictionary) -> Array:
	if _adj.is_empty() or _for_db != db.get_instance_id():
		_begin(gd, db)
	var held_a: Dictionary = _held.get(str(a.id), {})
	var out: Array = []
	for r in db.all("regions"):
		if str(r.get("holder", "")) != str(d.id):
			continue
		for nb in _adj.get(int(r.continent_id), []):
			if held_a.has(int(nb)):
				out.append(str(r.id))
				break
	out.sort()
	return out


static func _resolve_wars(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	strength: Dictionary,
	year: int,
	season_i: int,
	game_seed: String,
	pre_members: Variant = null
) -> Array:
	var c: Dictionary = _cfg(gd)
	var news: Array = []
	var rec: Dictionary = db.get_record("world", WARS)
	var stip: Dictionary = db.get_record(MoneyLedger.TABLE, "m_stipends").get("by_sect", {})
	var still: Array = []
	_fallen = {}
	var era_wear_mult: float = DynamicAgesEngine.active_modifier(db, "weariness_mult", gd)
	var members: Dictionary = pre_members as Dictionary if pre_members is Dictionary else {}
	if not (pre_members is Dictionary) and not rec.wars.is_empty():
		var war_sects := {}
		for w in rec.wars:
			war_sects[str(w.a)] = true
			war_sects[str(w.d)] = true
		members = _members_by_sect(db, war_sects)
	for w in rec.wars.duplicate():
		if bool(w.get("_forced_truce", false)):
			continue
		var a: Dictionary = db.get_record("sects", str(w.a))
		var d: Dictionary = db.get_record("sects", str(w.d))
		if a.is_empty() or d.is_empty() or str(a.get("status", "")) != "active" or str(d.get("status", "")) != "active":
			_end_war(db, w, a, d, "peace", 0)
			news.append_array(_emit_war_ended_and_treaty(db, w, a, d, year, season_i, "dissolved", "", [], true, false))
			continue
		var r := RandomNumberGenerator.new()
		r.seed = RngUtils.stable_hash("%s:war:%s:%d" % [game_seed, str(w.id), MapChange.abs_season(year, season_i)])
		var ea: float = r.randf_range(float(c.fortune[0]), float(c.fortune[1]))
		var ed: float = r.randf_range(float(c.fortune[0]), float(c.fortune[1]))
		var sa: float = float(strength.get(str(a.id), 0.0))
		var sd: float = float(strength.get(str(d.id), 0.0))
		var ta: float = sa * ea
		var td: float = sd * war_defense_mult(gd, db, w, d) * ed
		var dws: int = roundi(20.0 * (ta - td) / maxf(ta + td, 1e-9))
		w.ws = int(w.ws) + dws
		w.seasons = int(w.seasons) + 1
		var denom_s: float = maxf(sa + sd, 1e-9)
		var la: float = float(c.loss_k) * sd / denom_s
		var ld: float = float(c.loss_k) * sa / denom_s
		var pre_deaths: int = last_war_deaths
		var pre_dead_n: int = last_war_dead_recs.size()
		news.append_array(_war_losses(gd, db, money, a, la, year, season_i, members.get(str(a.id), [])))
		news.append_array(_war_losses(gd, db, money, d, ld, year, season_i, members.get(str(d.id), [])))
		var delta_cas: int = last_war_deaths - pre_deaths
		var delta_hi_rl: int = 0
		for di in range(pre_dead_n, last_war_dead_recs.size()):
			var drec_w: Variant = last_war_dead_recs[di]
			if drec_w is Dictionary and int((drec_w as Dictionary).get("realm_index", 0)) >= 3:
				delta_hi_rl += 1
		if delta_hi_rl > 0:
			w["high_realm_casualties"] = int(w.get("high_realm_casualties", 0)) + delta_hi_rl
		if delta_cas > 0:
			w["casualties"] = int(w.get("casualties", 0)) + delta_cas
			WorldLedgers.record_war(db, {
				"war_id": str(w.id),
				"source_id": "w_wars:" + str(w.id),
				"casualties": delta_cas,
				"add_casualties": true,
				"commanders": _war_commanders(a, d),
			})
		var st_war_mb: float = StorytellerRules.mult(db, "war_mult", gd)
		var base_mb_cas: int = DynamicAgesEngine.megabattle_casualty_threshold(gd)
		var mb_cas_thr: int = clampi(
			int(roundf(float(base_mb_cas) / clampf(pow(maxf(0.25, st_war_mb), 0.65), 0.65, 1.85))),
			8,
			36
		)
		if st_war_mb <= 0.70:
			var calm_mb_j: int = int(RngUtils.stable_hash("calm_mb_thr:%s:%s" % [_seed_s, str(w.get("id", ""))]) % 15) - 10
			mb_cas_thr = clampi(mb_cas_thr + calm_mb_j, 15, 28)
		var mb_hi_thr: int = DynamicAgesEngine.megabattle_high_realm_threshold(gd)
		if st_war_mb >= 1.75:
			mb_hi_thr = maxi(1, mb_hi_thr - 1)
		if (
			not bool(w.get("_mega_ruin_stamped", false))
			and (
				int(w.get("casualties", 0)) >= mb_cas_thr
				or int(w.get("high_realm_casualties", 0)) >= mb_hi_thr
			)
		):
			var mb_place_id: String = _pick_megabattle_place_id(db, w, a, d)
			if mb_place_id != "":
				var mb_res: Dictionary = DynamicAgesEngine.form_ruin(
					db,
					mb_place_id,
					"mega_battle",
					year,
					money,
					{"source_sect_id": str(d.id), "conqueror_id": str(a.id), "season": season_i, "gd": gd}
				)
				if bool(mb_res.get("ok", false)):
					w["_mega_ruin_stamped"] = true
					var mb_eid: String = str(mb_res.get("event_id", ""))
					if mb_eid != "":
						news.append(mb_eid)
		var pa: Dictionary = pulls_of(gd, db, a)
		var pd: Dictionary = pulls_of(gd, db, d)
		var w_base: float = float(c.get("weariness_base", 1.0))
		var w_lk: float = float(c.get("weariness_loss_k", 50.0))
		var w_sk: float = float(c.get("weariness_score_k", 0.5))
		w.w_a = (
			float(w.w_a)
			+ (
				w_base
				+ w_lk * la * (0.5 if bool(pa.get("half_loss_weariness", false)) else 1.0)
				+ maxf(0.0, -dws) * w_sk
			)
			* era_wear_mult
		)
		w.w_d = (
			float(w.w_d)
			+ (
				w_base
				+ w_lk * ld * (0.5 if bool(pd.get("half_loss_weariness", false)) else 1.0)
				+ maxf(0.0, dws) * w_sk
			)
			* era_wear_mult
		)
		for s in [a, d]:
			var ms: String = str(s.id) if str(s.get("kind", "")) == "great" else str(s.get("lord_id", ""))
			if ms == "":
				var srid: String = str(s.get("region_id", ""))
				if srid != "":
					ms = str(db.peek_record("regions", srid).get("holder", ""))
			if ms != "":
				money.transfer(
					"sect:%s" % s.id, "pool:%s" % ms, float(c.war_cost) * float(stip.get(str(s.id), 0.0)), "war_cost"
				)
			if (
				int(w.seasons) % int(c.military_drop_every) == 0
				and not (str(w.goal.kind) == "compact_enforce" and _is_compact_keeper(s))
			):
				_drop_level(gd, s, "military")
		var thr: int = maxi(1, int(w.goal.get("threshold", 30)))
		var lim_a: float = float(c.weariness_limit) + float(pa.get("weariness", 0.0))
		var lim_d: float = float(c.weariness_limit) + float(pd.get("weariness", 0.0))
		var tr_a: float = lim_a + float(pa.get("weariness_truce", 0.0))
		var tr_d: float = lim_d + float(pd.get("weariness_truce", 0.0))
		var end := ""
		if int(w.ws) >= thr:
			end = "won"
		elif int(w.ws) <= -thr:
			end = "failed"
		elif (
			(int(w.ws) > 0 and float(w.w_a) >= tr_a)
			or (int(w.ws) < 0 and float(w.w_d) >= tr_d)
			or (int(w.ws) == 0 and (float(w.w_a) >= tr_a or float(w.w_d) >= tr_d))
		):
			end = "truce"
		elif int(w.ws) > 0 and float(w.w_d) >= lim_d and absi(int(w.ws)) * 2 >= thr:
			end = "won"
		elif int(w.ws) < 0 and float(w.w_a) >= lim_a and absi(int(w.ws)) * 2 >= thr:
			end = "failed"
		if end == "":
			still.append(w)
		else:
			news.append_array(_conclude(gd, db, money, w, a, d, end, year, season_i))
	rec.wars = still.filter(func(x): return not bool(x.get("_forced_truce", false)))
	if not (rec.wars as Array).is_empty():
		rec["last_war_activity_year"] = year
	_drop_fallen_items(db, year, season_i)
	return news


static func _war_target_region_id(db: WorldDB, w: Dictionary, d: Dictionary) -> String:
	var g: Dictionary = w.get("goal", {})
	var gkind: String = str(g.get("kind", ""))
	var gid: String = str(g.get("id", ""))
	if gkind == "region" and gid != "":
		return gid
	if gkind == "site" and gid != "":
		var rid_p: String = str(db.peek_record("places", gid).get("region_id", ""))
		if rid_p != "":
			return rid_p
	if gkind == "vassal" and gid != "":
		var rid_v: String = str(db.peek_record("sects", gid).get("region_id", ""))
		if rid_v != "":
			return rid_v
	return str(d.get("region_id", ""))


## Formula F8 defender multiplier for war [param w]: `def_seat` (`1.20`) in defender's seat region or `1.00`
## in non-seat regions, plus `max` completed `ho_thanh_dai_tran` `A_cap(M=0.08, c_a=0.5)` in the defended region (`AC-GP-28`).
static func war_defense_mult(gd: GameData, db: WorldDB, w: Dictionary, d: Dictionary) -> float:
	var is_seat: bool = str(w.goal.kind) == "region" and str(w.goal.id) == str(d.get("region_id", ""))
	var base_seat: float = float(_cfg(gd).def_seat)
	if db == null or db.count(GreatProjects.TABLE) == 0:
		return base_seat if is_seat else 1.0
	return float(
		GreatProjects.region_defense_bonus(gd, db, _war_target_region_id(db, w, d), is_seat, base_seat).def_mult
	)


static func _war_losses(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	_s: Dictionary,
	share: float,
	year: int,
	season_i: int,
	members: Array = []
) -> Array:
	var alive: Array = members.filter(func(p): return bool(p.get("alive", false)))
	var dead_n: int = mini(int(floor(share * alive.size())), alive.size())
	var abs_s: int = MapChange.abs_season(year, season_i, gd)
	var news: Array = []
	for i in dead_n:
		var p: Dictionary = alive[i]
		var pid: String = str(p.id)
		var prev_sid: String = str(p.get("sect_id", "")).strip_edges()
		var was_leader: bool = (
			prev_sid != "" and str(db.peek_record("sects", prev_sid).get("leader_id", "")) == pid
		)
		MarketAuctions.on_person_death(db, pid, null)
		db.sync_purse(pid)
		p["estate_at_death"] = float(p.get("linh_thach", 0.0))
		WorldMoney.settle_death(gd, db, money, p, "", true)
		p["alive"] = false
		db.mark_dead(pid)
		p["death_cause"] = "Tử trận"
		p["death_year"] = year
		db.release_npc_beasts(p)
		BuildGenerator.clear_natal_bond(p)
		p["equipped"] = []
		p["equip_slots"] = {}
		db.put("people", p)
		Families.apply_widow_transition(gd, db, p)
		InteractionService.on_npc_death(db, pid, year, season_i)
		var loc: String = str(p.get("location_id", ""))
		TieTick.enqueue(db, {"kind": "death", "dead": pid, "killer": "", "known": false, "cause": "war", "place": loc})
		_fallen[pid] = loc
		var new_leader_id: String = Inheritance.settle_sect_leader(gd, db, p, null, null, abs_s)
		if was_leader:
			if prev_sid != "":
				var ps_mut: Dictionary = db.get_record("sects", prev_sid)
				if not ps_mut.is_empty() and str(ps_mut.get("kind", "")) == "great":
					ps_mut["collapse_pressure"] = float(ps_mut.get("collapse_pressure", 0.0)) + 22.0
					ps_mut["schism_pressure"] = float(ps_mut.get("schism_pressure", 0.0)) + 18.0
					db.put("sects", ps_mut)
			var succ_eid: String = record_sect_succession_change(
				db, prev_sid, pid, new_leader_id, "war_death", year, season_i, new_leader_id == "", "war_death"
			)
			if succ_eid != "":
				news.append(succ_eid)
		last_war_deaths += 1
		last_war_dead_recs.append(p)
	# War casualties give surviving combatants `scarred` (NPC Trait Vitality T2-03).
	if dead_n > 0 and gd != null and gd.registry != null and gd.registry.has_file(NpcTraits.FILE):
		var scar_n: int = mini(dead_n, mini(3, alive.size() - dead_n))
		for si in range(dead_n, dead_n + scar_n):
			var surv: Dictionary = alive[si] as Dictionary
			if bool(surv.get("alive", false)) and not bool(surv.get("is_player", false)):
				var surv_id: String = str(surv.get("id", ""))
				db.sync_purse(surv_id)
				NpcTraits.grant(gd, surv, "scarred", abs_s, "", db)
				db.put("people", surv)
				db.mark_s2_dirty(surv_id)
	return news


static func _drop_fallen_items(db: WorldDB, year: int = -1, season_i: int = -1) -> void:
	if _fallen.is_empty():
		return
	var ys: Vector2i = _ledger_now_year_season(db, year, season_i)
	for pid in _fallen:
		var loc: String = str(_fallen[pid])
		for item in db.items_of(str(pid)):
			db.set_owner(item, loc)
			db.mark_lost(item)
			ItemFactory.record_provenance(
				db,
				str(item.get("id", "")),
				"lost",
				ys.x,
				ys.y,
				{"from_person_id": str(pid), "place_id": loc, "cause_ref": "war_loss"},
				false
			)
	_fallen = {}


static func _members_by_sect(db: WorldDB, only_sects: Dictionary = {}) -> Dictionary:
	var out := {}
	var filter_sects: bool = not only_sects.is_empty()
	for p in db.living_raw():
		if (
			not bool(p.get("alive", false))
			or bool(p.get("is_player", false))
			or bool(p.get("is_beast", false))
			or p.has("cast_key")
		):
			continue
		var sid: String = str(p.get("sect_id", ""))
		if sid == "" or (filter_sects and not only_sects.has(sid)):
			continue
		if not out.has(sid):
			out[sid] = [p]
		else:
			(out[sid] as Array).append(p)
	for sid in out:
		out[sid].sort_custom(
			func(x: Dictionary, y: Dictionary) -> bool:
				var rx: int = int(x.get("realm_index", 0))
				var ry: int = int(y.get("realm_index", 0))
				return rx < ry or (rx == ry and str(x.id) < str(y.id))
		)
	return out


static func _drop_level(gd: GameData, s: Dictionary, track: String) -> void:
	if not s.has("invested"):
		return
	var lv: int = int(floor(SectEconomy.level_of(gd, track, float(s.invested.get(track, 0.0))) + 1e-9))
	s.invested[track] = SectEconomy.total_cost(gd, track, maxi(0, lv - 1))
	SectEconomy._refresh_levels(gd, s)


static func _conclude(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	w: Dictionary,
	a: Dictionary,
	d: Dictionary,
	end: String,
	year: int,
	season_i: int
) -> Array:
	var c: Dictionary = _cfg(gd)
	var news: Array = []
	var transferred_places: Array = []
	var ledger_outcome: String = "truce"
	var ledger_treaty: String = "truce"
	if end == "won":
		var gkind: String = str(w.goal.kind)
		if gkind == "compact_enforce":
			ledger_outcome = "compact_enforced"
			var wars_rec: Dictionary = db.get_record("world", WARS)
			var any_forced: bool = false
			for ow in wars_rec.get("wars", []):
				if str(ow.id) == str(w.id) or bool(ow.get("_forced_truce", false)) or str(ow.a) != str(d.id):
					continue
				if not (str(ow.get("goal", {}).get("kind", "")) in ["site", "vassal", "region"]):
					continue
				ow["_forced_truce"] = true
				any_forced = true
				var vic: Dictionary = db.get_record("sects", str(ow.d))
				_end_war(db, ow, d, vic, "truce", int(c.truce_seasons))
				news.append_array(
					_emit_war_ended_and_treaty(db, ow, d, vic, year, season_i, "forced_truce", "truce", [], true, true)
				)
				if not vic.is_empty():
					news.append(
						db.log_event(
							year,
							season_i,
							"sect_truce",
							"%s buộc %s và %s đình chiến." % [a.name, d.name, vic.name],
							[str(a.id), str(d.id), str(vic.id)],
							[],
							[],
							{
								"war": ow.id,
								"newsworthy": true,
								"category": "sects",
								"sect_id": str(a.id),
								"text_key": "history.sect_truce_forced",
								"text_params": {"s1": str(a.name), "s2": str(d.name), "s3": str(vic.name)},
							}
						)
					)
			if any_forced and wars_rec.has("wars"):
				wars_rec.wars = Array(wars_rec.wars).filter(func(x): return not bool(x.get("_forced_truce", false)))
			var fine_share: float = clampf(float(_ck_cfg(gd).get("compact_fine_share", 0.2)), 0.0, 1.0)
			var d_tr: float = maxf(0.0, float(d.get("treasury", 0.0)))
			var fine_amt: float = clampf(d_tr * fine_share, 0.0, d_tr)
			var fine_paid: float = (
				money.transfer("sect:%s" % str(d.id), "sect:%s" % str(a.id), fine_amt, "compact_fine")
				if (fine_amt > 0.0 and money != null)
				else 0.0
			)
			d["compact_breach"] = 0.0
			var ev_txt: String = (
				(
					"%s thắng %s, buộc đình chiến và nộp phạt %.0f linh thạch theo minh ước."
					% [a.name, d.name, fine_paid]
				)
				if fine_paid > 0.0
				else ("%s thắng %s, buộc đình chiến theo minh ước." % [a.name, d.name])
			)
			var cf_key: String = (
				"history.sect_war_won_compact_fine" if fine_paid > 0.0 else "history.sect_war_won_compact"
			)
			var w_ord_cf: int = int(w.get("war_ordinal", 1))
			var cf_params: Dictionary = {
				"s1": str(a.name),
				"s2": str(d.name),
				"war_ordinal": w_ord_cf,
				"war_ordinal_label": _ordinal_word(w_ord_cf),
			}
			if fine_paid > 0.0:
				cf_params["amount"] = int(roundf(fine_paid))
			news.append(
				db.log_event(
					year,
					season_i,
					"sect_war_won",
					ev_txt,
					[str(a.id), str(d.id)],
					[],
					[],
					{
						"war": w.id,
						"war_ordinal": w_ord_cf,
						"war_ordinal_label": _ordinal_word(w_ord_cf),
						"goal": w.goal,
						"compact_fine": fine_paid,
						"newsworthy": true,
						"category": "sects",
						"sect_id": str(a.id),
						"text_key": cf_key,
						"text_params": cf_params,
					}
				)
			)
		elif gkind == "border_clash":
			ledger_outcome = "attacker_won"
			var d_tr: float = maxf(0.0, float(d.get("treasury", 0.0)))
			var fine_amt: float = clampf(d_tr * 0.05, 0.0, d_tr)
			var fine_paid: float = (
				money.transfer("sect:%s" % str(d.id), "sect:%s" % str(a.id), fine_amt, "border_indemnity")
				if (fine_amt > 0.0 and money != null)
				else 0.0
			)
			var bc_txt: String = (
				(
					"%s thắng %s trong xung đột biên cảnh, thu bồi thường %.0f linh thạch."
					% [a.name, d.name, fine_paid]
				)
				if fine_paid > 0.0
				else ("%s thắng %s trong xung đột biên cảnh." % [a.name, d.name])
			)
			var bc_key: String = (
				"history.sect_war_won_border_fine" if fine_paid > 0.0 else "history.sect_war_won_border"
			)
			var w_ord_bc: int = int(w.get("war_ordinal", 1))
			var bc_params: Dictionary = {
				"s1": str(a.name),
				"s2": str(d.name),
				"war_ordinal": w_ord_bc,
				"war_ordinal_label": _ordinal_word(w_ord_bc),
			}
			if fine_paid > 0.0:
				bc_params["amount"] = int(roundf(fine_paid))
			news.append(
				db.log_event(
					year,
					season_i,
					"sect_war_won",
					bc_txt,
					[str(a.id), str(d.id)],
					[],
					[],
					{
						"war": w.id,
						"war_ordinal": w_ord_bc,
						"war_ordinal_label": _ordinal_word(w_ord_bc),
						"goal": w.goal,
						"border_indemnity": fine_paid,
						"newsworthy": true,
						"category": "sects",
						"sect_id": str(a.id),
						"text_key": bc_key,
						"text_params": bc_params,
					}
				)
			)
		else:
			ledger_outcome = "attacker_won"
			match gkind:
				"site":
					MapChange.transfer(db, str(w.goal.id), str(a.id), year, season_i, "chiến thắng", gd)
					transferred_places.append(str(w.goal.id))
					var p: Dictionary = db.get_record("places", str(w.goal.id))
					if p.has("site"):
						p.site["spoils"] = int(c.spoils_seasons)
				"region":
					MapChange.transfer(db, str(w.goal.id), str(a.id), year, season_i, "chiến thắng", gd)
					transferred_places.append(str(w.goal.id))
					_begin(gd, db)
					news.append_array(_check_fall(gd, db, money, d, a, year, season_i))
				"vassal":
					var v: Dictionary = db.get_record("sects", str(w.goal.id))
					if not v.is_empty():
						v["lord_id"] = str(a.id)
						v["loyalty"] = float(c.new_lord_loyalty)
						v["loyalty_state"] = loyalty_state(gd, float(v.loyalty))
				"rebellion":
					var nl: String = str(w.get("backer", ""))
					if nl == "":
						var best: float = -INF
						for b in _greats(db):
							if str(b.id) != str(d.id) and float(b.attitude.get(str(a.id), 0.0)) > best:
								best = float(b.attitude.get(str(a.id), 0.0))
								nl = str(b.id)
					a["lord_id"] = nl
					a["loyalty"] = float(c.new_lord_loyalty)
					a["loyalty_state"] = loyalty_state(gd, float(a.loyalty))
			if str(a.get("kind", "")) == "great" and gkind in ["site", "vassal", "region"]:
				var b_add: float = maxf(0.0, float(_ck_cfg(gd).get("breach_on_conquest_win", {}).get(gkind, 0.0)))
				if b_add > 0.0:
					a["compact_breach"] = float(a.get("compact_breach", 0.0)) + b_add
			var w_ord_cq: int = int(w.get("war_ordinal", 1))
			news.append(
				db.log_event(
					year,
					season_i,
					"sect_war_won",
					"%s thắng %s, đoạt %s." % [a.name, d.name, str(w.goal.name)],
					[str(a.id), str(d.id)],
					[],
					[],
					{
						"war": w.id,
						"war_ordinal": w_ord_cq,
						"war_ordinal_label": _ordinal_word(w_ord_cq),
						"newsworthy": true,
						"category": "sects",
						"sect_id": str(a.id),
						"text_key": "history.sect_war_won_conquest",
						"text_params": {
							"s1": str(a.name),
							"s2": str(d.name),
							"goal": str(w.goal.name),
							"war_ordinal": w_ord_cq,
							"war_ordinal_label": _ordinal_word(w_ord_cq),
						},
					}
				)
			)
		_grant_leader(gd, db, a, "battle_hardened", year, season_i)
		_grant_leader(gd, db, d, "shaken", year, season_i)
		if str(d.get("kind", "")) == "great" and str(d.get("status", "active")) == "active":
			var d_add_cp: float = 24.0 if str(w.goal.kind) == "region" else (16.0 if str(w.goal.kind) in ["site", "vassal"] else 12.0)
			if float(w.get("w_d", 0.0)) >= 28.0:
				d_add_cp += 8.0
			d["collapse_pressure"] = float(d.get("collapse_pressure", 0.0)) + d_add_cp
			d["last_war_victor_id"] = str(a.id)
			d["schism_pressure"] = float(d.get("schism_pressure", 0.0)) + 10.0
	elif end == "failed" and str(w.goal.kind) == "rebellion":
		ledger_outcome = "rebellion_crushed"
		a["loyalty"] = float(c.rebel_loyalty_after)
		a["loyalty_state"] = loyalty_state(gd, float(a.loyalty))
		news.append(
			db.log_event(
				year,
				season_i,
				"rebellion_crushed",
				"%s dẹp yên cuộc nổi dậy của %s." % [d.name, a.name],
				[str(a.id), str(d.id)],
				[],
				[],
				{
					"war": w.id,
					"newsworthy": true,
					"category": "sects",
					"sect_id": str(d.id),
					"text_key": "history.rebellion_crushed",
					"text_params": {"s1": str(d.name), "s2": str(a.name)},
				}
			)
		)
	elif end == "failed":
		ledger_outcome = "defender_won"
		_drop_level(gd, a, "military")
		_grant_leader(gd, db, a, "shaken", year, season_i)
		_grant_leader(gd, db, d, "battle_hardened", year, season_i)
		if str(a.get("kind", "")) == "great" and str(a.get("status", "active")) == "active":
			var a_add_cp: float = 16.0 + (8.0 if float(w.get("w_a", 0.0)) >= 28.0 else 0.0)
			a["collapse_pressure"] = float(a.get("collapse_pressure", 0.0)) + a_add_cp
			a["last_war_victor_id"] = str(d.id)
			a["schism_pressure"] = float(a.get("schism_pressure", 0.0)) + 8.0
		d.attitude[str(a.id)] = float(d.attitude.get(str(a.id), 0.0)) - float(c.failed_attitude)
		var w_ord_fl: int = int(w.get("war_ordinal", 1))
		news.append(
			db.log_event(
				year,
				season_i,
				"sect_war_failed",
				"%s đánh %s không thành." % [a.name, d.name],
				[str(a.id), str(d.id)],
				[],
				[],
				{
					"war": w.id,
					"war_ordinal": w_ord_fl,
					"war_ordinal_label": _ordinal_word(w_ord_fl),
					"newsworthy": true,
					"category": "sects",
					"sect_id": str(a.id),
					"text_key": "history.sect_war_failed",
					"text_params": {
						"s1": str(a.name),
						"s2": str(d.name),
						"war_ordinal": w_ord_fl,
						"war_ordinal_label": _ordinal_word(w_ord_fl),
					},
				}
			)
		)
	else:
		# Weariness truce: record pair exhaustion & drift mutual attitude modestly toward "cold peace" (T2-03).
		var w_rec_t: Dictionary = db.get_record("world", WARS)
		if not w_rec_t.is_empty():
			var pk_t: String = _war_pair_key(str(a.id), str(d.id))
			if not (w_rec_t.get("truce_count") is Dictionary):
				w_rec_t["truce_count"] = {}
			var tc_map: Dictionary = w_rec_t["truce_count"] as Dictionary
			tc_map[pk_t] = int(tc_map.get(pk_t, 0)) + 1
			db.put("world", w_rec_t)
		var drift: float = maxf(0.0, float(c.get("cold_peace_attitude_drift", 8.0)))
		if drift > 0.0 and not a.is_empty() and not d.is_empty():
			var aid_t: String = str(a.id)
			var did_t: String = str(d.id)
			if a.get("attitude") is Dictionary:
				var cur_ad: float = float((a.attitude as Dictionary).get(did_t, 0.0))
				if cur_ad < 0.0:
					(a.attitude as Dictionary)[did_t] = minf(0.0, cur_ad + drift)
			if d.get("attitude") is Dictionary:
				var cur_da: float = float((d.attitude as Dictionary).get(aid_t, 0.0))
				if cur_da < 0.0:
					(d.attitude as Dictionary)[aid_t] = minf(0.0, cur_da + drift)
			if a.get("grudge") is Dictionary and (a.grudge as Dictionary).has(did_t):
				(a.grudge as Dictionary)[did_t] = minf(0.0, float((a.grudge as Dictionary)[did_t]) + drift * 0.5)
			if d.get("grudge") is Dictionary and (d.grudge as Dictionary).has(aid_t):
				(d.grudge as Dictionary)[aid_t] = minf(0.0, float((d.grudge as Dictionary)[aid_t]) + drift * 0.5)
		var w_ord_tr: int = int(w.get("war_ordinal", 1))
		news.append(
			db.log_event(
				year,
				season_i,
				"sect_truce",
				"%s và %s đình chiến." % [a.name, d.name],
				[str(a.id), str(d.id)],
				[],
				[],
				{
					"war": w.id,
					"war_ordinal": w_ord_tr,
					"war_ordinal_label": _ordinal_word(w_ord_tr),
					"newsworthy": true,
					"category": "sects",
					"sect_id": str(a.id),
					"text_key": "history.sect_truce",
					"text_params": {
						"s1": str(a.name),
						"s2": str(d.name),
						"war_ordinal": w_ord_tr,
						"war_ordinal_label": _ordinal_word(w_ord_tr),
					},
				}
			)
		)
	_end_war(db, w, a, d, "truce", int(c.truce_seasons))
	news.append_array(
		_emit_war_ended_and_treaty(
			db, w, a, d, year, season_i, ledger_outcome, ledger_treaty, transferred_places, true, true
		)
	)
	return news


static func _grant_leader(gd: GameData, db: WorldDB, s: Dictionary, id: String, year: int, season_i: int) -> void:
	if not gd.registry.has_file(NpcTraits.FILE):
		return
	var head: Dictionary = db.get_record("people", str(s.get("leader_id", "")))
	if not head.is_empty() and bool(head.get("alive", false)):
		NpcTraits.grant(gd, head, id, MapChange.abs_season(year, season_i))
		var sid: String = str(s.get("id", ""))
		_season_pulls.erase(sid)
		_pulls.erase(sid)


static func _end_war(_db: WorldDB, _w: Dictionary, a: Dictionary, d: Dictionary, rel: String, truce: int) -> void:
	if a.is_empty() or d.is_empty():
		return
	a.wars.erase(str(d.id))
	d.wars.erase(str(a.id))
	_set_relation(a, d, rel)
	a.truce[str(d.id)] = truce
	d.truce[str(a.id)] = truce


static func _pick_megabattle_place_id(db: WorldDB, w: Dictionary, a: Dictionary, d: Dictionary) -> String:
	# Protect ALL active sect HQs (great & vassal/minor) and active market hubs from becoming ruined.
	var protected_places: Dictionary = {}
	for raw_s in db.table_view("sects").values():
		if raw_s is Dictionary and str((raw_s as Dictionary).get("status", "")) == "active":
			var hq_s: String = str((raw_s as Dictionary).get("hq_place_id", "")).strip_edges()
			if hq_s != "":
				protected_places[hq_s] = true
	for raw_m in db.table_view(WorldEconomy.TABLE).values():
		if raw_m is Dictionary:
			var m: Dictionary = raw_m as Dictionary
			var mid_s: String = str(m.get("id", ""))
			if mid_s.begins_with("mk:") and mid_s != "mk_links" and not bool(m.get("detached", false)):
				var hp: String = str(m.get("hub_place_id", "")).strip_edges()
				var pm: String = str(m.get("primary_market_place_id", "")).strip_edges()
				if hp != "":
					protected_places[hp] = true
				if pm != "":
					protected_places[pm] = true

	# Count existing active ruins per place so battles spread organically across the map instead of
	# stacking repeatedly on the exact same site (Backlog #6).
	var ruin_counts: Dictionary = {}
	var w_led_mb: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	if not w_led_mb.is_empty() and w_led_mb.get("ruins") is Array:
		for raw_ru in w_led_mb["ruins"] as Array:
			if raw_ru is Dictionary and bool((raw_ru as Dictionary).get("map_active", true)):
				var rpl_id: String = str((raw_ru as Dictionary).get("place_id", "")).strip_edges()
				if rpl_id != "":
					ruin_counts[rpl_id] = int(ruin_counts.get(rpl_id, 0)) + 1

	var war_salt: String = "%s:%s:%d" % [_seed_s, str(w.get("id", "")), int(w.get("seasons", 0))]
	var target_rid: String = _war_target_region_id(db, w, d)
	var a_id: String = str(a.get("id", ""))
	var d_id: String = str(d.get("id", ""))
	var g: Dictionary = w.get("goal", {}) if w.get("goal") is Dictionary else {}
	var gkind: String = str(g.get("kind", ""))
	var gid: String = str(g.get("id", ""))

	var region_cands: Array[String] = []
	var border_cands: Array[String] = []
	var fallback: Array[String] = []
	for raw_pl in db.table_view("places").values():
		if not (raw_pl is Dictionary):
			continue
		var pl: Dictionary = raw_pl as Dictionary
		if bool(pl.get("hidden", false)):
			continue
		var pid: String = str(pl.get("id", ""))
		if pid == "":
			continue
		var in_target_r: bool = target_rid != "" and str(pl.get("region_id", "")) == target_rid
		var is_prot: bool = protected_places.has(pid) or bool(pl.get("market", false))
		if in_target_r:
			if not is_prot:
				region_cands.append(pid)
			else:
				fallback.append(pid)
		elif not is_prot:
			var ph: String = str(pl.get("holder", ""))
			if ph == d_id or ph == a_id:
				border_cands.append(pid)

	# Prefer unscarred (0-ruin) places in the contested region, then unscarred places in either
	# belligerent's border regions, diversified deterministically by (seed, war_id, place_id) so
	# different seeds produce distinct first ruins and repeat wars spread geographically!
	var pool: Array[String] = []
	for pid_r in region_cands:
		if int(ruin_counts.get(pid_r, 0)) == 0:
			pool.append(pid_r)
	if pool.is_empty():
		for pid_b in border_cands:
			if int(ruin_counts.get(pid_b, 0)) == 0:
				pool.append(pid_b)
	if pool.is_empty():
		for pid_r2 in region_cands:
			if int(ruin_counts.get(pid_r2, 0)) < 2:
				pool.append(pid_r2)
	if pool.is_empty():
		for pid_b2 in border_cands:
			if int(ruin_counts.get(pid_b2, 0)) < 2:
				pool.append(pid_b2)
	if pool.is_empty():
		if gkind == "site" and gid != "" and db.has_record("places", gid) and not protected_places.has(gid):
			return gid
		pool = region_cands if not region_cands.is_empty() else border_cands
	if not pool.is_empty():
		var best_pid: String = ""
		var best_rc: int = 999999
		var best_h: int = 0
		for cid in pool:
			var rc_c: int = int(ruin_counts.get(cid, 0))
			var h_c: int = int(RngUtils.stable_hash("mb_place:%s:%s" % [war_salt, cid]) & 0x7FFFFFFFFFFFFFFF)
			if best_pid == "" or rc_c < best_rc or (rc_c == best_rc and (h_c > best_h or (h_c == best_h and cid < best_pid))):
				best_pid = cid
				best_rc = rc_c
				best_h = h_c
		return best_pid
	if not fallback.is_empty():
		fallback.sort()
		return fallback[0]
	return ""


static func _check_fall(
	gd: GameData, db: WorldDB, money: MoneyLedger, d: Dictionary, victor: Dictionary, year: int, season_i: int
) -> Array:
	var did: String = str(d.get("id", ""))
	if db.find("regions", func(r): return str(r.get("holder", "")) == did).size() > 0:
		return []
	var vid: String = str(victor.get("id", ""))
	# Transfer any residual places still held/claimed by the conquered sect so province & GP hooks fire cleanly.
	for raw_pl in db.all("places"):
		if not (raw_pl is Dictionary):
			continue
		var pl: Dictionary = raw_pl as Dictionary
		var pl_id: String = str(pl.get("id", ""))
		if str(pl.get("holder", "")) == did:
			MapChange.transfer(db, pl_id, vid, year, season_i, MapChange.CAUSE_CONQUEST, gd)
		elif str(pl.get("territory", "")) == did:
			pl["territory"] = vid
			db.put("places", pl)
	for v in SectEconomy.vassals(db, d):
		v["lord_id"] = vid
	# User ruling: keep surviving loyalist NPCs attached on conquest fall; they drift over subsequent seasons.
	var prev_leader_id: String = str(d.get("leader_id", "")).strip_edges()
	var hq_id: String = str(d.get("hq_place_id", "")).strip_edges()
	d["status"] = "fallen"
	d["state"] = "fallen"
	d["fell_year"] = year
	d["fell_season"] = season_i
	d["fell_abs_season"] = MapChange.abs_season(year, season_i, gd)
	d["conquered_by"] = vid
	_sanitize_fallen_sect_roster(db, d)
	db.put("sects", d)
	ProvinceBuildings.invalidate_bills(db)
	var fall_events: Array = []
	var ruin_handled_sweep: bool = false
	if hq_id != "" and db.has_record("places", hq_id):
		var ruin_res: Dictionary = DynamicAgesEngine.form_ruin(
			db,
			hq_id,
			"sect_fall",
			year,
			money,
			{"source_sect_id": did, "conqueror_id": vid, "season": season_i, "gd": gd}
		)
		if bool(ruin_res.get("ok", false)):
			ruin_handled_sweep = true
			var r_eid: String = str(ruin_res.get("event_id", ""))
			if r_eid != "":
				fall_events.append(r_eid)
			var gp_eid: String = str(ruin_res.get("gp_event_id", ""))
			if gp_eid != "":
				fall_events.append(gp_eid)
	if not ruin_handled_sweep and money != null:
		var bal_rem: float = maxf(0.0, money.balance("sect:%s" % did))
		if bal_rem > 0.0:
			money.transfer("sect:%s" % did, "sect:%s" % vid, 0.5 * bal_rem, "sect_shatter")
			var rem2: float = maxf(0.0, money.balance("sect:%s" % did))
			if rem2 > 0.0:
				var moved2: float = money.transfer("sect:%s" % did, "stash:%s" % vid, rem2, "sect_shatter")
				if moved2 < rem2:
					money.burn("sect:%s" % did, rem2 - moved2, "sect_shatter")
	fall_events.append(
		db.log_event(
			year,
			season_i,
			"sect_fallen",
			"%s diệt vong." % d.name,
			[did, vid],
			[],
			[],
			{
				"newsworthy": true,
				"category": "sects",
				"sect_id": did,
				"text_key": "history.sect_fallen",
				"text_params": {"s1": str(d.name)},
			}
		)
	)
	var succ_eid: String = record_sect_succession_change(
		db, did, prev_leader_id, "", "sect_dissolution", year, season_i, true, "conquest"
	)
	if succ_eid != "":
		fall_events.append(succ_eid)
	return fall_events


static func _fallen_drift_cfg(gd: GameData) -> Dictionary:
	if gd == null or (gd.registry != null and not gd.registry.has_file("sects_members")):
		return {}
	var raw: Variant = _cfg(gd).get("fallen_loyalist_drift", null)
	return raw as Dictionary if raw is Dictionary else {}


static func _sanitize_fallen_sect_roster(db: WorldDB, s: Dictionary) -> void:
	var sid: String = str(s.get("id", ""))
	if sid == "":
		return
	var clean_members: Array = []
	var seen := {}
	if s.get("members") is Array:
		for raw_pid in s.members as Array:
			var pid: String = str(raw_pid)
			if pid == "" or seen.has(pid):
				continue
			var p: Dictionary = db.peek_record("people", pid)
			if p.is_empty() or not bool(p.get("alive", false)) or str(p.get("sect_id", "")) != sid:
				continue
			seen[pid] = true
			clean_members.append(pid)
	s["members"] = clean_members
	var lid: String = str(s.get("leader_id", ""))
	if lid != "":
		var head: Dictionary = db.peek_record("people", lid)
		if head.is_empty() or not bool(head.get("alive", false)) or str(head.get("sect_id", "")) != sid:
			s["leader_id"] = ""


static func _pick_loyalist_destination_sect(
	gd: GameData,
	db: WorldDB,
	p: Dictionary,
	fallen_s: Dictionary,
	active_sects: Array,
	place_region: Dictionary,
	rng: RandomNumberGenerator
) -> Dictionary:
	var fallen_sid: String = str(fallen_s.get("id", ""))
	var fallen_align: String = str(fallen_s.get("alignment", "trung"))
	var conquered_by: String = str(fallen_s.get("conquered_by", ""))
	var pid: String = str(p.get("id", ""))
	var p_rid: String = str(place_region.get(str(p.get("location_id", "")), str(fallen_s.get("region_id", ""))))
	var has_lc: bool = p.get("linh_can") is Dictionary and not (p.get("linh_can") as Dictionary).is_empty()
	var lc: LinhCan = LinhCan.from_dict(p.get("linh_can") as Dictionary) if has_lc else null
	var hostile_line: float = (
		float(gd.file("sects_members").get("hostile_threshold", -30.0))
		if (gd != null and (gd.registry == null or gd.registry.has_file("sects_members")))
		else -30.0
	)
	var cands: Array = []
	var weights: PackedFloat64Array = PackedFloat64Array()
	var total_w: float = 0.0
	for raw_cand in active_sects:
		if not (raw_cand is Dictionary):
			continue
		var cand: Dictionary = raw_cand as Dictionary
		var cid: String = str(cand.get("id", ""))
		if cid == "" or cid == fallen_sid or str(cand.get("status", "")) != "active":
			continue
		var st_rec: Dictionary = db.peek_record(SectMembers.TABLE, "%s:%s" % [cid, pid])
		if not st_rec.is_empty():
			if bool(st_rec.get("expelled_from_sect", false)):
				continue
			if float(st_rec.get("standing", 0.0)) <= hostile_line:
				continue
		if has_lc and gd != null and not SectAdmission.is_no_lean(gd, cand):
			if not SectAdmission.admits_outer(gd, cand, lc):
				continue
		var calign: String = str(cand.get("alignment", "trung"))
		var opp: bool = (fallen_align == "chinh" and calign == "ma") or (fallen_align == "ma" and calign == "chinh")
		var w: float = 3.0 if calign == fallen_align else (0.3 if opp else 1.5)
		if p_rid != "" and str(cand.get("region_id", "")) == p_rid:
			w += 2.0
		if conquered_by != "" and cid != conquered_by:
			w += 1.0
		cands.append(cand)
		weights.append(w)
		total_w += w
	if cands.is_empty() or total_w <= 0.0:
		return {}
	var roll: float = rng.randf() * total_w
	var acc: float = 0.0
	for i in cands.size():
		acc += weights[i]
		if roll <= acc:
			return cands[i] as Dictionary
	return cands[cands.size() - 1] as Dictionary


## Deterministic seasonal drift for surviving loyalist NPCs attached to conquered/fallen sects (0 holdings).
## Over subsequent seasons after a sect falls, loyalists grow more willing to transfer to a compatible living
## sect or leave to become tán tu (`sect_id = ""`, `sect_rank = ""`), while keeping `members` deduplicated
## and `leader_id` free of dangling pointers.
static func tick_fallen_loyalist_drift(
	gd: GameData,
	db: WorldDB,
	year: int,
	season_i: int,
	game_seed: String = "",
	rng: RandomNumberGenerator = null,
	active_opt: Variant = null
) -> Dictionary:
	var stats := {"checked": 0, "transferred": 0, "became_loose": 0, "stayed": 0}
	if db == null:
		return stats
	var fallen_sects: Array = []
	for raw_s in db.all("sects"):
		if raw_s is Dictionary and str((raw_s as Dictionary).get("status", "")) == "fallen":
			fallen_sects.append(raw_s)
	if fallen_sects.is_empty():
		return stats
	fallen_sects.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))

	var dcfg: Dictionary = _fallen_drift_cfg(gd)
	var base_chance: float = clampf(float(dcfg.get("base_chance", FALLEN_DRIFT_BASE_CHANCE)), 0.0, 1.0)
	var step_per_season: float = maxf(0.0, float(dcfg.get("per_season_step", FALLEN_DRIFT_PER_SEASON_STEP)))
	var max_chance: float = clampf(float(dcfg.get("max_chance", FALLEN_DRIFT_MAX_CHANCE)), base_chance, 1.0)
	var transfer_share: float = clampf(float(dcfg.get("transfer_share", FALLEN_DRIFT_TRANSFER_SHARE)), 0.0, 1.0)
	var leader_mult: float = clampf(float(dcfg.get("leader_mult", FALLEN_DRIFT_LEADER_MULT)), 0.0, 1.0)
	var elder_mult: float = clampf(float(dcfg.get("elder_mult", FALLEN_DRIFT_ELDER_MULT)), 0.0, 1.0)
	var join_rank: String = (
		str(gd.session().get("sect", {}).get("join_rank", "ngoai_mon"))
		if (gd != null and gd.registry != null and gd.registry.has_file("session_actions"))
		else "ngoai_mon"
	)

	var cur_abs_s: int = MapChange.abs_season(year, season_i, gd)
	var drift_rng: RandomNumberGenerator = rng
	if drift_rng == null:
		drift_rng = RandomNumberGenerator.new()
		drift_rng.seed = RngUtils.stable_hash("%s:fallen_drift:%d" % [game_seed, cur_abs_s])

	var held_regions := {}
	for raw_r in db.all("regions"):
		if raw_r is Dictionary:
			var rh: String = str((raw_r as Dictionary).get("holder", ""))
			if rh != "":
				held_regions[rh] = true

	var eligible_fallen := {}
	for raw_fs in fallen_sects:
		var fs: Dictionary = raw_fs as Dictionary
		var fsid: String = str(fs.get("id", ""))
		if fsid == "":
			continue
		_sanitize_fallen_sect_roster(db, fs)
		if held_regions.has(fsid):
			continue
		var fell_abs: int = int(fs.get("fell_abs_season", -1))
		if fell_abs >= 0 and cur_abs_s <= fell_abs:
			db.put("sects", fs)
			continue
		eligible_fallen[fsid] = fs
	if eligible_fallen.is_empty():
		return stats

	var loyalists_by_sect := {}
	for raw_p in db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if (
			not bool(p.get("alive", false))
			or bool(p.get("is_player", false))
			or bool(p.get("is_beast", false))
			or p.has("cast_key")
		):
			continue
		var psid: String = str(p.get("sect_id", ""))
		if not eligible_fallen.has(psid):
			continue
		if not loyalists_by_sect.has(psid):
			loyalists_by_sect[psid] = [p]
		else:
			(loyalists_by_sect[psid] as Array).append(p)

	if loyalists_by_sect.is_empty():
		for fsid in eligible_fallen:
			db.put("sects", eligible_fallen[fsid] as Dictionary)
		return stats

	var active_sects: Array = active_opt as Array if active_opt is Array else _active(db)
	var place_region := {}
	for raw_pl in db.all("places"):
		if raw_pl is Dictionary:
			place_region[str((raw_pl as Dictionary).get("id", ""))] = str((raw_pl as Dictionary).get("region_id", ""))

	for raw_fs in fallen_sects:
		var fs: Dictionary = raw_fs as Dictionary
		var fsid: String = str(fs.get("id", ""))
		if not eligible_fallen.has(fsid):
			continue
		var loyalists: Array = loyalists_by_sect.get(fsid, []) as Array
		if loyalists.is_empty():
			db.put("sects", fs)
			continue
		loyalists.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
		var fell_abs: int = int(fs.get("fell_abs_season", -1))
		var elapsed: int = maxi(1, cur_abs_s - fell_abs) if fell_abs >= 0 else 1
		var season_p: float = minf(max_chance, base_chance + step_per_season * float(elapsed - 1))
		var fs_members: Array = fs.get("members", []) as Array

		for raw_p in loyalists:
			var p: Dictionary = raw_p as Dictionary
			var pid: String = str(p.get("id", ""))
			stats["checked"] = int(stats["checked"]) + 1
			var rk: String = str(p.get("sect_rank", ""))
			var mult: float = 1.0
			if pid == str(fs.get("leader_id", "")) or rk == "tong_chu":
				mult = leader_mult
			elif rk in ["truong_lao", "thai_thuong", "retired_head", "khach_khanh"]:
				mult = elder_mult
			var drift_p: float = clampf(season_p * mult, 0.0, 1.0)
			if drift_rng.randf() >= drift_p:
				stats["stayed"] = int(stats["stayed"]) + 1
				continue

			var dest: Dictionary = {}
			if not active_sects.is_empty() and drift_rng.randf() < transfer_share:
				dest = _pick_loyalist_destination_sect(gd, db, p, fs, active_sects, place_region, drift_rng)

			fs_members.erase(pid)
			if str(fs.get("leader_id", "")) == pid:
				fs["leader_id"] = ""
			p["former_sect_id"] = fsid

			if not dest.is_empty():
				var dest_id: String = str(dest.get("id", ""))
				SectMembers.sync_rank_transition(p, dest_id, join_rank, "")
				var dest_hq: String = str(dest.get("hq_place_id", ""))
				if dest_hq != "":
					p["home_id"] = dest_hq
				if not (dest.get("members") is Array):
					dest["members"] = []
				var dest_mems: Array = dest["members"] as Array
				if not dest_mems.has(pid):
					dest_mems.append(pid)
				db.put("sects", dest)
				p["_sect_transfer_reason"] = "sect_fallen"
				db.put("people", p)
				db.mark_s2_dirty(pid)
				db.note_inh_sect(p)
				stats["transferred"] = int(stats["transferred"]) + 1
			else:
				SectMembers.sync_rank_transition(p, "", "", "")
				p["_sect_transfer_reason"] = "sect_fallen"
				db.put("people", p)
				db.mark_s2_dirty(pid)
				db.note_inh_sect(p)
				stats["became_loose"] = int(stats["became_loose"]) + 1

		fs["members"] = fs_members
		_sanitize_fallen_sect_roster(db, fs)
		db.put("sects", fs)

	return stats


static func _loyalty(
	gd: GameData,
	db: WorldDB,
	strength: Dictionary,
	year: int,
	season_i: int,
	active_opt: Variant = null,
	greats_opt: Variant = null
) -> Array:
	var c: Dictionary = _cfg(gd)
	var news: Array = []
	var active: Array = active_opt as Array if active_opt is Array else _active(db)
	var greats: Array = (
		greats_opt as Array if greats_opt is Array else active.filter(func(s): return str(s.get("kind", "")) == "great")
	)
	var minors: Array = active.filter(func(s): return str(s.get("kind", "")) == "minor")
	var top1_id: String = ""
	var top1_s: float = 0.0
	var top2_s: float = 0.0
	for g in greats:
		var gs: float = float(strength.get(str(g.id), 0.0))
		if gs > top1_s:
			top2_s = top1_s
			top1_s = gs
			top1_id = str(g.id)
		elif gs > top2_s:
			top2_s = gs
	var k_tax: float = float(c.k_tax)
	var k_prot: float = float(c.k_prot)
	var k_rest: float = float(c.k_rest)
	var k_refuse: float = float(c.k_refuse)
	var inv_ln2: float = 1.0 / log(2.0)
	for v in minors:
		var lid: String = str(v.get("lord_id", ""))
		var lord: Dictionary = db.get_record("sects", lid)
		if lord.is_empty() or str(lord.get("status", "")) != "active":
			continue
		var threat: float = top2_s if lid == top1_id else top1_s
		var prot: float = clampf(
			log(maxf(float(strength.get(lid, 0.0)), 1e-9) / maxf(threat, 1e-9)) * inv_ln2, -1.0, 1.0
		)
		var loy: float = float(v.get("loyalty", 60.0))
		loy += k_tax * (2 - int(lord.get("dials", {}).get("tax", 2))) + k_prot * prot + k_rest * (60.0 - loy)
		loy += float(pulls_of(gd, db, v).get("loyalty", 0.0)) + float(pulls_of(gd, db, lord).get("loyalty", 0.0))
		if (
			lord.get("wars") is Array
			and not (lord.wars as Array).is_empty()
			and str(v.get("loyalty_state", "")) == "defiant"
		):
			loy -= k_refuse
		v["loyalty"] = clampf(loy, 0.0, 100.0)
		v["loyalty_state"] = loyalty_state(gd, float(v.loyalty))
		if str(v.loyalty_state) != "defiant" or (v.get("wars") is Array and (v.wars as Array).has(lid)):
			continue
		for b in greats:
			if (
				str(b.id) != lid
				and float(b.attitude.get(str(v.id), 0.0)) >= float(c.seek_attitude)
				and float(b.attitude.get(lid, 0.0)) <= 0.0
			):
				v["lord_id"] = str(b.id)
				v["loyalty"] = float(c.new_lord_loyalty)
				v["loyalty_state"] = loyalty_state(gd, float(v.loyalty))
				lord.attitude[str(b.id)] = float(lord.attitude.get(str(b.id), 0.0)) - float(c.seek_lord_attitude)
				news.append(
					db.log_event(
						year,
						season_i,
						"vassal_new_lord",
						"%s bỏ %s, quy phục %s." % [v.name, lord.name, b.name],
						[str(v.id), lid, str(b.id)],
						[],
						[],
						{
							"newsworthy": true,
							"category": "sects",
							"sect_id": str(v.id),
							"text_key": "history.vassal_new_lord",
							"text_params": {"s1": str(v.name), "s2": str(lord.name), "s3": str(b.name)},
						}
					)
				)
				break
		if str(v.get("lord_id", "")) == lid:
			news.append_array(_maybe_rebel(gd, db, v, lord, strength, year, season_i, greats))
	return news


static func _attach_region_to_active_market_db(
	gd: GameData, db: WorldDB, region_id: String, preferred_sect_id: String = ""
) -> String:
	if db == null or region_id == "" or db.count(WorldEconomy.TABLE) <= 0:
		return ""
	var reg: Dictionary = db.get_record("regions", region_id)
	if reg.is_empty():
		return ""
	var active_markets: Array = DynamicAgesEngine._active_market_records(db)
	if active_markets.is_empty():
		return ""
	var target_mid: String = ""
	if preferred_sect_id != "":
		var pref_mid: String = WorldEconomy.market_id(preferred_sect_id)
		if db.has_record(WorldEconomy.TABLE, pref_mid):
			target_mid = pref_mid
	if target_mid == "":
		var existing_mid: String = WorldEconomy.market_of_region(db, reg)
		if existing_mid != "" and db.has_record(WorldEconomy.TABLE, existing_mid):
			target_mid = existing_mid
	if target_mid == "":
		var r_tile: Array = Array(reg.get("centre_tile", [0, 0]))
		var rx: float = float(r_tile[0]) if r_tile.size() >= 1 else 0.0
		var ry: float = float(r_tile[1]) if r_tile.size() >= 2 else 0.0
		var best_d: float = INF
		for raw_m in active_markets:
			var m: Dictionary = raw_m as Dictionary
			var ht: Array = Array(m.get("hub_tile", [0, 0]))
			var hx: float = float(ht[0]) if ht.size() >= 1 else 0.0
			var hy: float = float(ht[1]) if ht.size() >= 2 else 0.0
			var d2: float = (rx - hx) * (rx - hx) + (ry - hy) * (ry - hy)
			if target_mid == "" or d2 < best_d:
				best_d = d2
				target_mid = str(m.get("id", ""))
	if target_mid == "":
		return ""
	var changed_any: bool = false
	for raw_m2 in active_markets:
		var m2: Dictionary = db.get_record(WorldEconomy.TABLE, str((raw_m2 as Dictionary).get("id", "")))
		var m2_id: String = str(m2.get("id", ""))
		var regs_d: Dictionary = m2.get("regions", {}) as Dictionary if m2.get("regions") is Dictionary else {}
		if m2_id == target_mid:
			if not regs_d.has(region_id):
				regs_d[region_id] = {"d": WorldEconomy._hub_distance(reg, m2, null), "p_loc": {}}
				m2["regions"] = regs_d
				db.put(WorldEconomy.TABLE, m2)
				changed_any = true
		elif regs_d.has(region_id):
			regs_d.erase(region_id)
			m2["regions"] = regs_d
			db.put(WorldEconomy.TABLE, m2)
			changed_any = true
	if changed_any and gd != null:
		WorldEconomy._build_links(gd, db, null)
		WorldEconomy.invalidate_wset(db)
	return target_mid


static func _close_wars_for_fallen_sect(db: WorldDB, sid: String, year: int, season_i: int, outcome: String = "dissolved") -> void:
	if db == null or sid == "":
		return
	var w_rec: Dictionary = db.get_record("world", WARS)
	if not w_rec.is_empty() and w_rec.get("wars") is Array:
		var kept: Array = []
		var changed: bool = false
		for raw_w in w_rec["wars"] as Array:
			if not (raw_w is Dictionary):
				continue
			var w: Dictionary = raw_w as Dictionary
			var wa: String = str(w.get("a", ""))
			var wd: String = str(w.get("d", ""))
			if wa == sid or wd == sid:
				changed = true
				var opp_id: String = wd if wa == sid else wa
				if opp_id != "" and db.has_record("sects", opp_id):
					var opp: Dictionary = db.get_record("sects", opp_id)
					var owars: Array = Array(opp.get("wars", [])).duplicate()
					owars.erase(sid)
					opp["wars"] = owars
					var orel: Dictionary = (opp.get("relation", {}) as Dictionary).duplicate() if opp.get("relation") is Dictionary else {}
					orel[sid] = "peace"
					opp["relation"] = orel
					var otr: Dictionary = (opp.get("truce", {}) as Dictionary).duplicate() if opp.get("truce") is Dictionary else {}
					otr[sid] = 0
					opp["truce"] = otr
					db.put("sects", opp)
				var wid: String = str(w.get("id", "")).strip_edges()
				if wid != "":
					WorldLedgers.record_war(db, {
						"war_id": wid,
						"source_id": "w_wars:" + wid,
						"status": "ended",
						"end_year": year,
						"end_season": season_i,
						"outcome": outcome,
						"treaty_kind": "sect_shattered",
					})
			else:
				kept.append(w)
		if changed:
			w_rec["wars"] = kept
			db.put("world", w_rec)


const _SECT_SUFFIX_SET := {
	"tông": true, "cung": true, "các": true, "môn": true, "phái": true,
	"điện": true, "viện": true, "đạo": true, "giáo": true, "sơn": true,
	"cốc": true, "lâu": true, "đường": true, "trại": true, "hội": true,
}

const _SPLINTER_PREFIXES: PackedStringArray = [
	"Bắc", "Nam", "Đông", "Tây", "Xích", "Huyền", "Thương", "Linh",
	"Tử", "Bạch", "Cửu", "Thái", "Chân", "Minh", "Lăng", "Tinh",
]

const _SPLINTER_SECOND_ROOTS: PackedStringArray = [
	"Tiêu", "Hàn", "Kiếm", "Lôi", "Hỏa", "Sương", "Nguyệt", "Long",
	"Phượng", "Hạc", "Đỉnh", "Uyên", "Lâm", "Khê", "Phong", "Hà",
]


static func _extract_sect_root(sect_name: String) -> String:
	var toks: PackedStringArray = sect_name.strip_edges().split(" ", false)
	if toks.size() <= 1:
		return sect_name.strip_edges().to_lower()
	if _SECT_SUFFIX_SET.has(toks[toks.size() - 1].to_lower()):
		var root_toks := PackedStringArray()
		for i in range(toks.size() - 1):
			root_toks.append(toks[i])
		return " ".join(root_toks).strip_edges().to_lower()
	return sect_name.strip_edges().to_lower()


static func _generate_distinct_splinter_name(
	gd: GameData, db: WorldDB, parent_name: String, seed_key: String
) -> String:
	var taken_full: Dictionary = {}
	var taken_roots: Dictionary = {}
	for raw_s in db.table_view("sects").values():
		if raw_s is Dictionary:
			var sn: String = str((raw_s as Dictionary).get("name", "")).strip_edges()
			if sn != "":
				taken_full[sn] = true
				taken_roots[_extract_sect_root(sn)] = true
	var parent_root: String = _extract_sect_root(parent_name)
	if parent_root != "":
		taken_roots[parent_root] = true
	var r := RandomNumberGenerator.new()
	r.seed = RngUtils.stable_hash(seed_key)
	var names: Dictionary = gd.file("world_names") if (gd != null and gd.registry != null and gd.registry.has_file("world_names")) else {}
	var suffixes: Array = Array(names.get("sect_suffix", ["Tông", "Cung", "Các", "Môn", "Phái", "Điện"]))
	if suffixes.is_empty():
		suffixes = ["Tông", "Cung", "Các", "Môn", "Phái", "Điện"]
	for _i in 64:
		var pfx: String = _SPLINTER_PREFIXES[r.randi() % _SPLINTER_PREFIXES.size()]
		var sec: String = _SPLINTER_SECOND_ROOTS[r.randi() % _SPLINTER_SECOND_ROOTS.size()]
		if pfx.to_lower() == sec.to_lower():
			continue
		var root_cand: String = "%s %s" % [pfx, sec]
		var root_low: String = root_cand.to_lower()
		if taken_roots.has(root_low):
			continue
		var suf: String = str(suffixes[r.randi() % suffixes.size()])
		var full_cand: String = "%s %s" % [root_cand, suf]
		if not taken_full.has(full_cand):
			return full_cand
	return _generate_unique_sect_name(gd, db, seed_key + ":fb")


static func _generate_unique_sect_name(gd: GameData, db: WorldDB, seed_key: String) -> String:
	var taken: Dictionary = {}
	var taken_roots: Dictionary = {}
	for raw_s in db.table_view("sects").values():
		if raw_s is Dictionary:
			var sn: String = str((raw_s as Dictionary).get("name", "")).strip_edges()
			if sn != "":
				taken[sn] = true
				taken_roots[_extract_sect_root(sn)] = true
	var r := RandomNumberGenerator.new()
	r.seed = RngUtils.stable_hash(seed_key)
	var names: Dictionary = gd.file("world_names") if (gd != null and gd.registry != null and gd.registry.has_file("world_names")) else {}
	var firsts: Array = Array(names.get("sect_first", ["Thiên Hạo", "Thanh Huyền", "Tử Tiêu", "Cửu U", "Huyền Thiên", "Bạch Lộ"]))
	var suffixes: Array = Array(names.get("sect_suffix", ["Tông", "Cung", "Các", "Môn", "Phái", "Điện"]))
	for _i in 48:
		var fst: String = str(RngUtils.pick(r, firsts))
		var nm: String = "%s %s" % [fst, RngUtils.pick(r, suffixes)]
		if not taken.has(nm) and not taken_roots.has(fst.strip_edges().to_lower()):
			return nm
	for _j in 32:
		var pfx: String = _SPLINTER_PREFIXES[r.randi() % _SPLINTER_PREFIXES.size()]
		var sec: String = _SPLINTER_SECOND_ROOTS[r.randi() % _SPLINTER_SECOND_ROOTS.size()]
		var rc: String = "%s %s" % [pfx, sec]
		var nm2: String = "%s %s" % [rc, RngUtils.pick(r, suffixes)]
		if not taken.has(nm2) and not taken_roots.has(rc.to_lower()):
			return nm2
	return "%s %s" % [str(firsts[0]), str(suffixes[0])]


## Organic Great Sect Collapse / Shatter (`Backlog #1`):
## Shatters a collapsed Great Sect WITHOUT God Mode, forming a Permanent Ruin (`sect_fall`) at its
## fallen HQ via `DynamicAgesEngine.form_ruin()` (protecting the continent's last active market,
## cancelling active auctions, sweeping 50/50 treasury + orphaned pools via `MoneyLedger` with zero
## minted stones), transferring regions to conqueror or bordering Great Sect, re-attaching markets,
## and optionally spinning surviving loyal disciples into a successor minor sect.
static func organic_shatter_great_sect(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	target_sect: Dictionary,
	conqueror_id: String,
	year: int,
	season_i: int,
	game_seed: String = "",
	cause_tag: String = "military_collapse",
	sect_realm_counts: Dictionary = {}
) -> Dictionary:
	if db == null or target_sect.is_empty():
		return {"ok": false, "reason": "invalid_args", "events": []}
	var sid: String = str(target_sect.get("id", "")).strip_edges()
	if sid == "" or str(target_sect.get("status", "")) != "active" or str(target_sect.get("kind", "")) != "great":
		return {"ok": false, "reason": "not_active_great", "events": []}

	var hq_id: String = str(target_sect.get("hq_place_id", "")).strip_edges()
	var sname: String = str(target_sect.get("name", sid))
	var prev_leader_id: String = str(target_sect.get("leader_id", "")).strip_edges()
	var active_markets_pre: Array = DynamicAgesEngine._active_market_records(db)

	# Determine surviving destination sect for conquered/migrated regions & vassals.
	var dest_sid: String = ""
	if conqueror_id != "" and conqueror_id != sid:
		var c_peek: Dictionary = db.peek_record("sects", conqueror_id)
		if not c_peek.is_empty() and str(c_peek.get("status", "")) == "active" and str(c_peek.get("kind", "")) == "great":
			dest_sid = conqueror_id
	if dest_sid == "":
		var bmap: Dictionary = DynamicAgesEngine._bordering_great_sects(db, sid, gd)
		var bkeys: Array = bmap.keys()
		bkeys.sort()
		for bk in bkeys:
			var bsid: String = str(bk)
			var bpeek: Dictionary = db.peek_record("sects", bsid)
			if bsid != "" and bsid != sid and str(bpeek.get("status", "")) == "active" and str(bpeek.get("kind", "")) == "great":
				dest_sid = bsid
				break
	if dest_sid == "":
		dest_sid = DynamicAgesEngine._nearest_active_market_sect(db, hq_id, sid, active_markets_pre)
	if dest_sid == "":
		for g_s in _greats(db):
			var gsid: String = str((g_s as Dictionary).get("id", ""))
			if gsid != "" and gsid != sid:
				dest_sid = gsid
				break
	if dest_sid == "":
		return {"ok": false, "reason": "no_surviving_great", "events": []}

	var events_out: Array = []

	# 1. Delegate escrow refund, 50/50 MoneyLedger sweep, market detachment (with >=1 active market guard),
	#    Permanent Ruin creation, and `sect_shattered` Great Power Shift event to DynamicAgesEngine.form_ruin().
	var ruin_res: Dictionary = {}
	if hq_id != "" and db.has_record("places", hq_id):
		ruin_res = DynamicAgesEngine.form_ruin(
			db,
			hq_id,
			"sect_fall",
			year,
			money,
			{
				"source_sect_id": sid,
				"conqueror_id": dest_sid,
				"season": season_i,
				"gd": gd,
			}
		)
		if bool(ruin_res.get("ok", false)):
			var reid: String = str(ruin_res.get("event_id", ""))
			if reid != "":
				events_out.append(reid)
			var gpeid: String = str(ruin_res.get("gp_event_id", ""))
			if gpeid != "":
				events_out.append(gpeid)
			var hq_rec: Dictionary = db.get_record("places", hq_id)
			if str(hq_rec.get("sect_id", "")) == sid:
				hq_rec["sect_id"] = ""
				db.put("places", hq_rec)
	if not bool(ruin_res.get("ok", false)) and money != null:
		DynamicAgesEngine._cancel_sect_and_place_auctions(db, sid, hq_id, null)
		var bal_rem: float = maxf(0.0, money.balance("sect:" + sid))
		if bal_rem > 0.0:
			money.transfer("sect:" + sid, "sect:" + dest_sid, bal_rem, "sect_shatter")

	# 2. Close active wars referencing this shattered sect.
	_close_wars_for_fallen_sect(db, sid, year, season_i, "sect_shattered")

	# 3. Transfer controlled regions & residual places. When `dest_sid` is already a runaway
	#    hegemon (>= 40% of continent or hegemony_ratio >= 2.0), partition conquered regions across
	#    smaller surviving Great Sects so a single empire cannot swallow four fallen sects unchecked.
	var migrated_regions: Array[String] = []
	var dest_regions_added: Array[String] = []
	var total_regs_sh: int = maxi(1, db.count("regions"))
	var reg_cnt_sh: Dictionary = {}
	for raw_rsh in db.table_view("regions").values():
		if raw_rsh is Dictionary:
			var rh_sh: String = str((raw_rsh as Dictionary).get("holder", "")).strip_edges()
			if rh_sh != "":
				reg_cnt_sh[rh_sh] = int(reg_cnt_sh.get(rh_sh, 0)) + 1
	var r1_sh: Dictionary = DynamicAgesEngine.rank1_info(db)
	var dest_share_pre: float = float(int(reg_cnt_sh.get(dest_sid, 0))) / float(total_regs_sh)
	var partition_spoils: bool = (
		dest_share_pre >= 0.40
		or (str(r1_sh.get("rank1_id", "")) == dest_sid and float(r1_sh.get("ratio", 1.0)) >= 2.0)
	)
	var spoil_pool: Array[String] = []
	if partition_spoils:
		for g_sp in _greats(db):
			var gsp_id: String = str((g_sp as Dictionary).get("id", "")).strip_edges()
			if gsp_id != "" and gsp_id != sid and gsp_id != dest_sid:
				var gsp_share: float = float(int(reg_cnt_sh.get(gsp_id, 0))) / float(total_regs_sh)
				if gsp_share < 0.40:
					spoil_pool.append(gsp_id)
		spoil_pool.sort_custom(func(a: String, b: String) -> bool:
			var ca: int = int(reg_cnt_sh.get(a, 0))
			var cb: int = int(reg_cnt_sh.get(b, 0))
			return ca < cb if ca != cb else a < b
		)
	var reg_ids: Array = db.table_view("regions").keys()
	reg_ids.sort()
	var spoil_idx: int = 0
	var region_owner_by_rid: Dictionary = {}
	for raw_rid in reg_ids:
		var rid: String = str(raw_rid)
		var rpeek: Dictionary = db.peek_record("regions", rid)
		if str(rpeek.get("holder", "")) != sid:
			continue
		var target_owner: String = dest_sid
		if partition_spoils and not spoil_pool.is_empty():
			# Pick the currently smallest eligible surviving Great Sect deterministically.
			target_owner = spoil_pool[spoil_idx % spoil_pool.size()]
			spoil_idx += 1
			reg_cnt_sh[target_owner] = int(reg_cnt_sh.get(target_owner, 0)) + 1
			spoil_pool.sort_custom(func(a: String, b: String) -> bool:
				var ca: int = int(reg_cnt_sh.get(a, 0))
				var cb: int = int(reg_cnt_sh.get(b, 0))
				return ca < cb if ca != cb else a < b
			)
		MapChange.transfer(db, rid, target_owner, year, season_i, MapChange.CAUSE_CONQUEST, gd)
		migrated_regions.append(rid)
		region_owner_by_rid[rid] = target_owner
		if target_owner == dest_sid:
			dest_regions_added.append(rid)
		else:
			var sp_owner_rec: Dictionary = db.get_record("sects", target_owner)
			if not sp_owner_rec.is_empty():
				var sp_regs_o: Array = Array(sp_owner_rec.get("regions", [])).duplicate()
				if not sp_regs_o.has(rid):
					sp_regs_o.append(rid)
				sp_owner_rec["regions"] = sp_regs_o
				db.put("sects", sp_owner_rec)

	var dest_rec: Dictionary = db.get_record("sects", dest_sid)
	if not dest_rec.is_empty():
		var d_regs: Array = Array(dest_rec.get("regions", [])).duplicate()
		for mrid in dest_regions_added:
			if not d_regs.has(mrid):
				d_regs.append(mrid)
		dest_rec["regions"] = d_regs
		db.put("sects", dest_rec)

	var pl_ids: Array = db.table_view("places").keys()
	pl_ids.sort()
	var successor_place: Dictionary = {}
	for raw_plid in pl_ids:
		var plid: String = str(raw_plid)
		var pl_peek: Dictionary = db.peek_record("places", plid)
		var ph: String = str(pl_peek.get("holder", ""))
		var pt: String = str(pl_peek.get("territory", ""))
		var ps: String = str(pl_peek.get("sect_id", ""))
		if ph != sid and pt != sid and ps != sid:
			continue
		var pl_owner: String = str(region_owner_by_rid.get(str(pl_peek.get("region_id", "")), dest_sid))
		if plid != hq_id and ph == sid:
			MapChange.transfer(db, plid, pl_owner, year, season_i, MapChange.CAUSE_CONQUEST, gd)
		var pl_rec: Dictionary = db.get_record("places", plid)
		if str(pl_rec.get("sect_id", "")) == sid:
			pl_rec["sect_id"] = ""
		if str(pl_rec.get("holder", "")) == sid:
			pl_rec["holder"] = pl_owner
		if str(pl_rec.get("territory", "")) == sid:
			pl_rec["territory"] = pl_owner
		db.put("places", pl_rec)
		if (
			successor_place.is_empty()
			and plid != hq_id
			and str(pl_rec.get("sect_id", "")).strip_edges() == ""
			and not bool(pl_rec.get("hidden", false))
			and not bool(pl_rec.get("market", false))
			and str(pl_rec.get("status", "")) != "ruined"
			and str(pl_rec.get("kind", "")) in ["village", "town", "peak", "gorge", "forest", "lake", "island"]
		):
			successor_place = pl_rec

	if db.count(WorldEconomy.TABLE) > 0:
		for mrid2 in migrated_regions:
			var m_owner: String = str(region_owner_by_rid.get(mrid2, dest_sid))
			_attach_region_to_active_market_db(gd, db, mrid2, m_owner)
		if gd != null:
			WorldEconomy._build_links(gd, db, null)
		WorldEconomy.invalidate_wset(db)

	# 4. Reassign vassal minor sects cleanly (become independent or pledge to dest_sid).
	var all_sids: Array = db.table_view("sects").keys()
	all_sids.sort()
	for raw_vsid in all_sids:
		var vsid: String = str(raw_vsid)
		if vsid == sid:
			continue
		var vpeek: Dictionary = db.peek_record("sects", vsid)
		if str(vpeek.get("lord_id", "")) == sid and str(vpeek.get("status", "active")) == "active":
			var vrec: Dictionary = db.get_record("sects", vsid)
			vrec["lord_id"] = ""
			vrec["loyalty"] = 50.0
			vrec["loyalty_state"] = "independent"
			db.put("sects", vrec)

	# 5. Collect surviving living members and spin off a successor remnant minor sect if an elder survives.
	var living_members: Array[Dictionary] = []
	for raw_p in db.living_raw():
		if raw_p is Dictionary:
			var p: Dictionary = raw_p as Dictionary
			if bool(p.get("alive", false)) and not bool(p.get("is_beast", false)) and str(p.get("sect_id", "")) == sid:
				living_members.append(p)
	living_members.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: int = int(a.get("realm_index", 0))
		var rb: int = int(b.get("realm_index", 0))
		if ra != rb:
			return ra > rb
		return str(a.get("id", "")) < str(b.get("id", ""))
	)

	var remnant_sid: String = ""
	var remnant_founder: Dictionary = {}
	if not successor_place.is_empty():
		for cand_p in living_members:
			if not bool(cand_p.get("is_player", false)) and int(cand_p.get("realm_index", 0)) >= 2:
				remnant_founder = cand_p
				break
	if not remnant_founder.is_empty():
		var rem_name: String = _generate_unique_sect_name(gd, db, "%s:remnant:%s:%d" % [game_seed, sid, year])
		var c: Dictionary = _cfg(gd)
		var lv: Dictionary = {"holdings": 1, "institutions": 1, "military": 1, "trade": 1}
		var inv: Dictionary = {}
		var spend: Dictionary = {}
		for tr in SectEconomy.TRACKS:
			inv[tr] = SectEconomy.total_cost(gd, tr, 1.0) if gd != null else 2000.0
			spend[tr] = 0.0
		var rem_rec := {
			"name": rem_name,
			"key": "remnant_%s_%d_%d" % [sid, year, season_i],
			"kind": "minor",
			"alignment": str(target_sect.get("alignment", "trung")),
			"specialty": str(target_sect.get("specialty", "")),
			"hq_place_id": str(successor_place.get("id", "")),
			"region_id": str(successor_place.get("region_id", "")),
			"leader_id": str(remnant_founder.get("id", "")),
			"members": [],
			"status": "active",
			"state": "steady",
			"founded_year": year,
			"successor_of": sid,
			"levels": lv,
			"invested": inv,
			"spend": spend,
			"treasury": 0.0,
			"lord_id": "",
			"loyalty": 50.0,
			"loyalty_state": "independent",
			"attitude": {dest_sid: -75.0},
			"grudge": {dest_sid: -35.0},
			"relation": {dest_sid: "feud"},
			"truce": {},
			"wars": [],
			"dials": Dictionary(gd.file("sects_members").get("default_dials", {})).duplicate() if gd != null else {},
		}
		remnant_sid = db.add("sects", rem_rec)
		var rem_members: Array = []
		var f_id: String = str(remnant_founder.get("id", ""))
		if money != null:
			var f_bal: float = maxf(0.0, money.balance("npc:" + f_id))
			if f_bal >= 400.0:
				money.transfer("npc:" + f_id, "sect:" + remnant_sid, minf(f_bal * 0.5, float(c.get("found_treasury", 3000.0))), "sect_founding")
		var succ_pl_id: String = str(successor_place.get("id", ""))
		var succ_pl_mut: Dictionary = db.get_record("places", succ_pl_id)
		var cur_succ_sid: String = str(succ_pl_mut.get("sect_id", "")).strip_edges()
		if cur_succ_sid == "" or cur_succ_sid == sid:
			succ_pl_mut["sect_id"] = remnant_sid
			db.put("places", succ_pl_mut)
		var keep_cap: int = mini(28, maxi(6, int(living_members.size() * 0.25)))
		for m_p in living_members:
			var mpid: String = str(m_p.get("id", ""))
			if bool(m_p.get("is_player", false)):
				db.sync_purse(mpid)
				m_p["former_sect_id"] = sid
				m_p["sect_id"] = ""
				m_p["sect_rank"] = ""
				m_p["_sect_transfer_reason"] = "sect_shattered"
				last_released_player_sect_id = sid
				db.put("people", m_p)
				continue
			db.sync_purse(mpid)
			if mpid == f_id:
				m_p["sect_id"] = remnant_sid
				m_p["sect_rank"] = "tong_chu"
				if m_p.has("authored_rank"):
					m_p["authored_rank"] = ""
				m_p["_sect_transfer_reason"] = "remnant_founded"
				NpcMemories.append_life_ledger_on_record(m_p, {
					"y": year,
					"sn": season_i,
					"kind": "sect_elder",
					"other_id": "",
					"other_name": "",
					"place_id": succ_pl_id,
					"sect_id": remnant_sid,
					"item_name": "",
					"detail": "succeeded:tong_chu",
					"ev_id": "tong_chu:%s:%d:%d" % [mpid, year, season_i],
				})
				rem_members.append(mpid)
				last_founded_founders.append(m_p)
			elif rem_members.size() < keep_cap and (int(RngUtils.stable_hash("rem_keep:%s:%s" % [sid, mpid]) % 100) < 35):
				m_p["sect_id"] = remnant_sid
				m_p["_sect_transfer_reason"] = "remnant_founded"
				rem_members.append(mpid)
				last_founded_founders.append(m_p)
			else:
				m_p["former_sect_id"] = sid
				m_p["sect_id"] = ""
				m_p["sect_rank"] = ""
				m_p["_sect_transfer_reason"] = "sect_shattered"
			db.put("people", m_p)
			db.mark_hook_dirty(mpid)
			db.mark_s2_dirty(mpid)
		var rem_mut: Dictionary = db.get_record("sects", remnant_sid)
		rem_mut["members"] = rem_members
		db.put("sects", rem_mut)
		WorldLedgers.record_succession(db, remnant_sid, {
			"sect_name": rem_name,
			"leader_id": f_id,
			"leader_name": str(remnant_founder.get("name", f_id)),
			"start_year": year,
			"start_season": season_i,
			"role": "founder",
			"reign_cause_ref": "sect_remnant",
			"skip_close_prev": true,
		})
		var rem_f_name: String = str(remnant_founder.get("name", f_id))
		var rem_pl_name: String = str(successor_place.get("name", succ_pl_id))
		var fallen_name: String = str(target_sect.get("name", sid))
		var rem_eid: String = db.log_event_owned(
			year,
			season_i,
			"sect_founded_new",
			"%s lập %s tại %s từ tàn dư %s." % [rem_f_name, rem_name, rem_pl_name, fallen_name],
			[f_id],
			[succ_pl_id],
			[remnant_sid, sid],
			{
				"news": true,
				"newsworthy": true,
				"chronicle": true,
				"category": "sects",
				"sect_id": remnant_sid,
				"successor_of": sid,
				"remnant_founded": true,
				"text_key": "history.sect_founded_new",
				"text_params": {
					"founder": rem_f_name,
					"sect": rem_name,
					"place": rem_pl_name,
					"lord": fallen_name,
				},
			}
		)
		if rem_eid != "":
			events_out.append(rem_eid)
	else:
		for m_p2 in living_members:
			var mpid2: String = str(m_p2.get("id", ""))
			db.sync_purse(mpid2)
			m_p2["former_sect_id"] = sid
			m_p2["sect_id"] = ""
			m_p2["sect_rank"] = ""
			m_p2["_sect_transfer_reason"] = "sect_shattered"
			if bool(m_p2.get("is_player", false)):
				last_released_player_sect_id = sid
			db.put("people", m_p2)
			db.mark_hook_dirty(mpid2)
			db.mark_s2_dirty(mpid2)

	# 6. Mark Great Sect fallen, close dynasty reign, invalidate caches, emit chronicle.
	var srec: Dictionary = db.get_record("sects", sid)
	srec["status"] = "fallen"
	srec["state"] = "fallen"
	srec["fell_year"] = year
	srec["fell_season"] = season_i
	srec["fell_abs_season"] = MapChange.abs_season(year, season_i, gd)
	srec["conquered_by"] = dest_sid
	srec["leader_id"] = ""
	srec["members"] = []
	srec["regions"] = []
	srec["wars"] = []
	srec["collapse_pressure"] = 0.0
	srec["cause"] = cause_tag
	db.put("sects", srec)
	if sect_realm_counts.has(sid):
		sect_realm_counts.erase(sid)
	var w_cd_sh: Dictionary = db.get_record("world", WARS)
	if not w_cd_sh.is_empty():
		w_cd_sh["last_organic_shatter_year"] = year
		db.put("world", w_cd_sh)
	ProvinceBuildings.invalidate_bills(db)
	invalidate_site_v(db)
	_WorldSimBackend.invalidate_geo_cache(db)

	events_out.append(
		db.log_event(
			year,
			season_i,
			"sect_fallen",
			"%s diệt vong." % sname,
			[sid, dest_sid],
			[hq_id] if hq_id != "" else [],
			[sid, dest_sid],
			{
				"news": true,
				"newsworthy": true,
				"category": "sects",
				"sect_id": sid,
				"organic_shatter": true,
				"remnant_sect_id": remnant_sid,
				"cause": cause_tag,
				"text_key": "history.sect_fallen",
				"text_params": {"s1": sname},
			}
		)
	)
	var succ_eid: String = record_sect_succession_change(
		db, sid, prev_leader_id, "", "sect_dissolution", year, season_i, true, cause_tag
	)
	if succ_eid != "":
		events_out.append(succ_eid)
	return {
		"ok": true,
		"sect_id": sid,
		"dest_sect_id": dest_sid,
		"remnant_sect_id": remnant_sid,
		"ruin": ruin_res.get("ruin", {}),
		"events": events_out,
	}


## Organic Great Schism (`Backlog #1`):
## Splits an overextended or factionalized Great Sect (or long-reigning Hegemon), carving out
## ~35-45% of its non-HQ regions (at least 1), ~35-40% of its non-player disciples, and 35% of
## its treasury (strictly via `MoneyLedger.transfer`, ZERO minted stones) into a rival splinter
## sect led by an ambitious elder, triggering immediate feud/war and emitting a `sect_schism` shift!
static func trigger_organic_great_schism(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	parent_sect: Dictionary,
	year: int,
	season_i: int,
	game_seed: String = "",
	sect_realm_counts: Dictionary = {},
	cause: String = ""
) -> Dictionary:
	if db == null or parent_sect.is_empty():
		return {"ok": false, "reason": "invalid_args", "events": []}
	var pid_s: String = str(parent_sect.get("id", "")).strip_edges()
	if pid_s == "" or str(parent_sect.get("status", "")) != "active" or str(parent_sect.get("kind", "")) != "great":
		return {"ok": false, "reason": "not_active_great", "events": []}

	var seat_rid: String = str(parent_sect.get("region_id", "")).strip_edges()
	var held_rids: Array[String] = []
	var non_seat_rids: Array[String] = []
	for raw_r in db.table_view("regions").values():
		if raw_r is Dictionary and str((raw_r as Dictionary).get("holder", "")) == pid_s:
			var rid_s: String = str((raw_r as Dictionary).get("id", "")).strip_edges()
			if rid_s != "":
				held_rids.append(rid_s)
				if rid_s != seat_rid:
					non_seat_rids.append(rid_s)
	held_rids.sort()
	non_seat_rids.sort()
	if non_seat_rids.is_empty():
		return {"ok": false, "reason": "insufficient_regions", "events": []}

	# Find highest-realm living non-player, non-leader member to lead the splinter branch.
	var parent_leader_id: String = str(parent_sect.get("leader_id", "")).strip_edges()
	var living_members: Array[Dictionary] = []
	for raw_p in db.living_raw():
		if raw_p is Dictionary:
			var p: Dictionary = raw_p as Dictionary
			if bool(p.get("alive", false)) and not bool(p.get("is_beast", false)) and str(p.get("sect_id", "")) == pid_s:
				living_members.append(p)
	var splinter_leader: Dictionary = {}
	for cand in living_members:
		var cpid: String = str(cand.get("id", ""))
		if cpid == "" or cpid == parent_leader_id or bool(cand.get("is_player", false)):
			continue
		if int(cand.get("realm_index", 0)) < 2:
			continue
		if (
			splinter_leader.is_empty()
			or int(cand.get("realm_index", 0)) > int(splinter_leader.get("realm_index", 0))
			or (int(cand.get("realm_index", 0)) == int(splinter_leader.get("realm_index", 0)) and cpid < str(splinter_leader.get("id", "")))
		):
			splinter_leader = cand
	if splinter_leader.is_empty():
		return {"ok": false, "reason": "no_rival_elder", "events": []}

	# Pick ~35-50% of parent's total regions (50% for cataclysmic overextended hegemons, 45% for >= 6 regions, strictly non-seat).
	var st_war_sc: float = StorytellerRules.mult(db, "war_mult", gd)
	var is_cataclysmic_heg: bool = st_war_sc > 1.3 and held_rids.size() >= 5
	var take_share: float = 0.50 if is_cataclysmic_heg else (0.45 if held_rids.size() >= 6 else 0.40)
	var take_n: int = clampi(int(roundf(float(held_rids.size()) * take_share)), 1, non_seat_rids.size())
	non_seat_rids.sort_custom(func(a: String, b: String) -> bool:
		var ha: int = int(RngUtils.stable_hash("schism_reg:%s:%s:%d:%s" % [game_seed, pid_s, year, a]) & 0x7FFFFFFFFFFFFFFF)
		var hb: int = int(RngUtils.stable_hash("schism_reg:%s:%s:%d:%s" % [game_seed, pid_s, year, b]) & 0x7FFFFFFFFFFFFFFF)
		return ha > hb if ha != hb else a < b
	)
	var taken_rids: Array[String] = []
	for ti in take_n:
		taken_rids.append(non_seat_rids[ti])
	taken_rids.sort()
	var taken_set: Dictionary = {}
	for trid in taken_rids:
		taken_set[trid] = true

	# Pick HQ place inside the taken regions (prefer unoccupied city/town/sect_hall, non-ruined;
	# NEVER steal a place whose `sect_id` belongs to another active sect).
	var hq_place_id: String = ""
	var hq_best_score: int = -1
	var pl_keys: Array = db.table_view("places").keys()
	pl_keys.sort()
	for raw_plid in pl_keys:
		var plid: String = str(raw_plid)
		var pl: Dictionary = db.peek_record("places", plid)
		if bool(pl.get("hidden", false)) or str(pl.get("status", "")) == "ruined":
			continue
		if not taken_set.has(str(pl.get("region_id", ""))):
			continue
		var pl_sid: String = str(pl.get("sect_id", "")).strip_edges()
		if pl_sid != "" and pl_sid != pid_s:
			var occ_sect: Dictionary = db.peek_record("sects", pl_sid)
			if occ_sect.is_empty() or str(occ_sect.get("status", "active")) == "active":
				continue
		var pk: String = str(pl.get("kind", ""))
		var psc: int = 3 if pk in ["city", "sect_hall"] else (2 if pk in ["town", "market"] else 1)
		if pl_sid == "":
			psc += 10
		if psc > hq_best_score:
			hq_best_score = psc
			hq_place_id = plid
	if hq_place_id == "":
		return {"ok": false, "reason": "no_splinter_hq", "events": []}
	var hq_pl_peek: Dictionary = db.peek_record("places", hq_place_id)
	var hq_region_id: String = str(hq_pl_peek.get("region_id", taken_rids[0])).strip_edges()
	if hq_region_id == "":
		hq_region_id = taken_rids[0]

	var cfg_da: Dictionary = DynamicAgesEngine.config(gd)
	var great_cap: int = maxi(1, int(cfg_da.get("great_sect_global_cap", 9)))
	var active_greats_now: int = _greats(db).size()
	var splinter_kind: String = "great" if active_greats_now < great_cap else "minor"

	var sp_name: String = _generate_distinct_splinter_name(
		gd, db, str(parent_sect.get("name", "")), "%s:schism:%s:%d" % [game_seed, pid_s, year]
	)
	var sp_leader_id: String = str(splinter_leader.get("id", ""))
	var p_levels: Dictionary = parent_sect.get("levels", {}) as Dictionary if parent_sect.get("levels") is Dictionary else {}
	var sp_levels: Dictionary = {}
	var sp_inv: Dictionary = {}
	var sp_spend: Dictionary = {}
	for tr in SectEconomy.TRACKS:
		var lv_v: int = maxi(1, int(p_levels.get(tr, 2)) - 1)
		sp_levels[tr] = lv_v
		sp_inv[tr] = SectEconomy.total_cost(gd, tr, float(lv_v)) if gd != null else 2000.0
		sp_spend[tr] = 0.0

	var p_align: String = str(parent_sect.get("alignment", "trung"))
	var sp_align: String = p_align
	if p_align == "chinh" and int(RngUtils.stable_hash("schism_align:%s:%d" % [pid_s, year]) % 3) == 0:
		sp_align = "trung"

	var sp_rec := {
		"name": sp_name,
		"key": "schism_%s_%d_%d" % [pid_s, year, season_i],
		"kind": splinter_kind,
		"tier": 2 if splinter_kind == "great" else 3,
		"alignment": sp_align,
		"specialty": str(parent_sect.get("specialty", "")),
		"hq_place_id": hq_place_id,
		"region_id": hq_region_id,
		"regions": taken_rids.duplicate(),
		"leader_id": sp_leader_id,
		"members": [],
		"status": "active",
		"state": "steady",
		"founded_year": year,
		"schism_parent_id": pid_s,
		"levels": sp_levels,
		"invested": sp_inv,
		"spend": sp_spend,
		"treasury": 0.0,
		"lord_id": "",
		"loyalty": 50.0,
		"loyalty_state": "independent",
		"attitude": {pid_s: -85.0},
		"grudge": {pid_s: -45.0},
		"relation": {pid_s: "feud"},
		"truce": {},
		"wars": [],
		"dials": {
			"tax": 2,
			"expansion": 3,
			"openness": 2,
			"war_readiness": 3,
			"recruitment": 3,
		},
	}
	var sp_id: String = db.add("sects", sp_rec)

	# Transfer 35% of parent treasury strictly via MoneyLedger (100% conserved, ZERO stones minted!).
	if money != null:
		var p_bal: float = maxf(0.0, money.balance("sect:" + pid_s))
		if p_bal > 0.0:
			money.transfer("sect:" + pid_s, "sect:" + sp_id, p_bal * 0.35, "sect_schism")

	# Transfer taken regions cleanly via MapChange.transfer().
	for trid2 in taken_rids:
		MapChange.transfer(db, trid2, sp_id, year, season_i, "sect_schism", gd)
	var hq_pl_mut: Dictionary = db.get_record("places", hq_place_id)
	hq_pl_mut["sect_id"] = sp_id
	hq_pl_mut["holder"] = sp_id
	db.put("places", hq_pl_mut)

	# Split ~38% of living non-player disciples into the splinter branch (mandatory sync_purse before put!).
	# Register every moved member in `last_founded_founders` and decrement `sect_realm_counts[pid_s]`
	# so WorldTicker's S3->S4->S7 SoA & stipend counters stay 100% synchronized (`|gap| == 0`).
	var parent_members_new: Array = []
	var sp_members_new: Array = []
	var src_rc_v: Variant = sect_realm_counts.get(pid_s, null)
	var src_rc: Array = src_rc_v as Array if src_rc_v is Array else []
	for m_p in living_members:
		var mpid: String = str(m_p.get("id", ""))
		if mpid == sp_leader_id:
			db.sync_purse(mpid)
			m_p["sect_id"] = sp_id
			m_p["sect_rank"] = "tong_chu"
			if m_p.has("authored_rank"):
				m_p["authored_rank"] = ""
			m_p["_sect_transfer_reason"] = "schism"
			NpcMemories.append_life_ledger_on_record(m_p, {
				"y": year,
				"sn": season_i,
				"kind": "sect_elder",
				"other_id": "",
				"other_name": "",
				"place_id": hq_place_id,
				"sect_id": sp_id,
				"item_name": "",
				"detail": "succeeded:tong_chu",
				"ev_id": "tong_chu:%s:%d:%d" % [mpid, year, season_i],
			})
			db.put("people", m_p)
			db.mark_hook_dirty(mpid)
			db.mark_s2_dirty(mpid)
			sp_members_new.append(mpid)
			last_founded_founders.append(m_p)
			if not src_rc.is_empty():
				var rl_l: int = clampi(int(m_p.get("realm_index", 0)), 0, src_rc.size() - 1)
				src_rc[rl_l] = maxi(0, int(src_rc[rl_l]) - 1)
		elif mpid == parent_leader_id or bool(m_p.get("is_player", false)):
			parent_members_new.append(mpid)
		else:
			var split_h: int = int(RngUtils.stable_hash("schism_mem:%s:%d:%s" % [game_seed, year, mpid]) % 100)
			var split_cut: int = 45 if is_cataclysmic_heg else 38
			if split_h < split_cut:
				db.sync_purse(mpid)
				m_p["sect_id"] = sp_id
				m_p["_sect_transfer_reason"] = "schism"
				db.put("people", m_p)
				db.mark_hook_dirty(mpid)
				db.mark_s2_dirty(mpid)
				sp_members_new.append(mpid)
				last_founded_founders.append(m_p)
				if not src_rc.is_empty():
					var rl_m: int = clampi(int(m_p.get("realm_index", 0)), 0, src_rc.size() - 1)
					src_rc[rl_m] = maxi(0, int(src_rc[rl_m]) - 1)
			else:
				parent_members_new.append(mpid)

	var p_mut: Dictionary = db.get_record("sects", pid_s)
	_ensure_sect_politics_fields(p_mut)
	var p_regs: Array = Array(p_mut.get("regions", [])).duplicate()
	for trid3 in taken_rids:
		p_regs.erase(trid3)
	p_mut["regions"] = p_regs
	p_mut["members"] = parent_members_new
	p_mut["schism_pressure"] = 0.0
	p_mut["last_schism_year"] = year
	p_mut.attitude[sp_id] = -85.0
	p_mut.grudge[sp_id] = -45.0
	p_mut.relation[sp_id] = "feud"
	db.put("sects", p_mut)

	var sp_mut: Dictionary = db.get_record("sects", sp_id)
	sp_mut["members"] = sp_members_new
	sp_mut["s0"] = float(strengths(gd, db, [sp_mut]).get(sp_id, 100.0)) if gd != null else 100.0
	db.put("sects", sp_mut)

	WorldLedgers.record_succession(db, sp_id, {
		"sect_name": sp_name,
		"leader_id": sp_leader_id,
		"leader_name": str(splinter_leader.get("name", sp_leader_id)),
		"start_year": year,
		"start_season": season_i,
		"role": "founder",
		"reign_cause_ref": "sect_schism",
		"skip_close_prev": true,
	})

	ProvinceBuildings.invalidate_bills(db)
	invalidate_site_v(db)
	_WorldSimBackend.invalidate_geo_cache(db)
	_begin(gd, db)

	# Record schism timestamp and let intense feud (-85 attitude / -45 grudge) play out via diplomacy
	# & alliances rather than forcing an instant suicidal 1-on-1 war on the exact founding season.
	var events_out: Array = []
	var w_rec: Dictionary = db.get_record("world", WARS)
	if not w_rec.is_empty():
		w_rec["last_organic_schism_year"] = year
		db.put("world", w_rec)

	var eff_schism_cause: String = cause.strip_edges()
	if eff_schism_cause == "":
		eff_schism_cause = "hegemon_overextension" if held_rids.size() >= 5 else "doctrinal_rift"
	var gp_eid: String = DynamicAgesEngine.record_sect_schism(db, pid_s, sp_id, year, season_i, eff_schism_cause)
	if gp_eid != "":
		events_out.append(gp_eid)

	var p_name: String = str(p_mut.get("name", pid_s))
	events_out.append(
		db.log_event(
			year,
			season_i,
			"sect_founded_new",
			"%s chia rẽ nội bộ, %s tách ra lập %s." % [p_name, str(splinter_leader.get("name", sp_leader_id)), sp_name],
			[sp_leader_id, sp_id, pid_s],
			[hq_place_id],
			[pid_s, sp_id],
			{
				"news": true,
				"newsworthy": true,
				"category": "sects",
				"sect_id": sp_id,
				"parent_sect_id": pid_s,
				"organic_schism": true,
				"text_key": "history.sect_founded_new",
				"text_params": {
					"founder": str(splinter_leader.get("name", sp_leader_id)),
					"sect": sp_name,
					"place": str(db.peek_record("places", hq_place_id).get("name", hq_place_id)),
					"lord": p_name,
				},
			}
		)
	)
	return {
		"ok": true,
		"parent_sect_id": pid_s,
		"splinter_sect_id": sp_id,
		"splinter_kind": splinter_kind,
		"taken_regions": taken_rids,
		"moved_members": sp_members_new.size(),
		"events": events_out,
	}


## Seasonal organic Great Sect Collapse/Shatter & Great Schism accumulator (`Backlog #1`).
## Zero `session.rng` draws (pure deterministic `RngUtils.stable_hash` streams only).
## Pure deterministic continental drama floor / diplomatic tension ramp when wars stall quiet
## under `standard`+ Storyteller rules (`peaceful_dao` stays genuinely calm). Zero `session.rng` draws.
static func continental_drama_floor(
	gd: GameData, db: WorldDB, year: int, wars_rec: Dictionary
) -> Dictionary:
	var inactive := {
		"active": false,
		"t": 0.0,
		"quiet_years": 0,
		"tension_friction": 0.0,
		"odds_discount": 0.0,
		"readiness_relief_t": 0.35,
	}
	if db == null or wars_rec.is_empty():
		return inactive
	if not Array(wars_rec.get("wars", [])).is_empty():
		return inactive
	var df_cfg: Dictionary = DynamicAgesEngine.drama_floor_config(gd)
	var min_st_war: float = float(df_cfg.get("min_storyteller_war_mult", 0.85))
	var st_war: float = StorytellerRules.mult(db, "war_mult", gd)
	if st_war < min_st_war:
		return inactive
	var last_war_y: int = int(wars_rec.get("last_war_activity_year", year))
	var quiet_y: int = maxi(0, year - last_war_y)
	var start_y: int = maxi(0, int(df_cfg.get("quiet_war_start_years", 10)))
	var full_y: int = maxi(start_y + 1, int(df_cfg.get("quiet_war_full_years", 26)))
	if quiet_y < start_y:
		return inactive
	var raw_t: float = clampf(float(quiet_y - start_y) / float(full_y - start_y), 0.0, 1.0)
	var st_scale: float = clampf(st_war, 1.0, 1.8)
	return {
		"active": raw_t > 0.0,
		"t": raw_t,
		"quiet_years": quiet_y,
		"tension_friction": clampf(float(df_cfg.get("max_border_tension", 34.0)) * raw_t * st_scale, 0.0, 48.0),
		"odds_discount": clampf(float(df_cfg.get("max_odds_discount", 0.25)) * raw_t * st_scale, 0.0, 0.35),
		"readiness_relief_t": float(df_cfg.get("readiness_relief_t", 0.35)),
	}


## Deterministic Year-1201 Spring opening flashpoints (`1-2` organic hotspots: bordering Great Sect
## feud/tension + living young prodigy rivalry). Pure `RngUtils.stable_hash`, zero `session.rng`,
## `SAVE_VERSION = 3` clean (persisted on `world:w_wars`), reload-safe & Native<->GDScript parity.
static func _seed_y1201_opening_flashpoints(
	gd: GameData,
	db: WorldDB,
	_active: Array,
	greats: Array,
	year: int,
	season_i: int,
	game_seed: String,
	wars_rec: Dictionary
) -> Array:
	var news: Array = []
	wars_rec["y1201_flashpoints_seeded"] = true
	var flashpoints: Array = []
	var st_war: float = StorytellerRules.mult(db, "war_mult", gd)
	var aggressive_ok: bool = st_war >= float(DynamicAgesEngine.drama_floor_config(gd).get("min_storyteller_war_mult", 0.85))

	# Flashpoint 1: Border feud / rival sect tension between two non-keeper Great Sects.
	var best_a: Dictionary = {}
	var best_b: Dictionary = {}
	var best_score: float = -INF
	var best_tie: int = -1
	for i in greats.size():
		var sa: Dictionary = greats[i] as Dictionary
		if _is_compact_keeper(sa) or str(sa.get("status", "")) != "active":
			continue
		var aid: String = str(sa.id)
		for j in range(i + 1, greats.size()):
			var sb: Dictionary = greats[j] as Dictionary
			if _is_compact_keeper(sb) or str(sb.get("status", "")) != "active":
				continue
			var bid: String = str(sb.id)
			if _borders(gd, db, sa, sb) <= 0:
				continue
			var rel_ab: String = str((sa.get("relation", {}) as Dictionary).get(bid, "peace"))
			if rel_ab in ["war", "truce"]:
				continue
			var att_ab: float = float((sa.get("attitude", {}) as Dictionary).get(bid, 0.0))
			var fr_ab: float = friction(gd, db, sa, sb)
			var score: float = fr_ab * 1.5 - att_ab
			var tie_h: int = int(RngUtils.stable_hash("fp_border:%s:%s:%s" % [game_seed, aid, bid]) % 10000)
			if score > best_score + 0.01 or (absf(score - best_score) <= 0.01 and tie_h > best_tie):
				best_score = score
				best_tie = tie_h
				best_a = sa
				best_b = sb
	if not best_a.is_empty() and not best_b.is_empty():
		var aid1: String = str(best_a.id)
		var bid1: String = str(best_b.id)
		if not (best_a.get("grudge") is Dictionary):
			best_a["grudge"] = {}
		if not (best_b.get("grudge") is Dictionary):
			best_b["grudge"] = {}
		if not (best_a.get("attitude") is Dictionary):
			best_a["attitude"] = {}
		if not (best_b.get("attitude") is Dictionary):
			best_b["attitude"] = {}
		if not (best_a.get("relation") is Dictionary):
			best_a["relation"] = {}
		if not (best_b.get("relation") is Dictionary):
			best_b["relation"] = {}
		var g_push: float = -24.0 if aggressive_ok else -10.0
		best_a.grudge[bid1] = minf(float(best_a.grudge.get(bid1, 0.0)), g_push)
		best_b.grudge[aid1] = minf(float(best_b.grudge.get(aid1, 0.0)), g_push)
		if aggressive_ok:
			best_a.attitude[bid1] = minf(float(best_a.attitude.get(bid1, 0.0)), -42.0)
			best_b.attitude[aid1] = minf(float(best_b.attitude.get(aid1, 0.0)), -42.0)
			if str(best_a.relation.get(bid1, "peace")) != "feud":
				_set_relation(best_a, best_b, "feud")
			var fp_eid: String = db.log_event(
				year,
				season_i,
				"sect_feud",
				"%s và %s trở mặt thành thù." % [best_a.name, best_b.name],
				[aid1, bid1],
				[],
				[],
				{
					"newsworthy": true,
					"category": "sects",
					"sect_id": aid1,
					"flashpoint": true,
					"flashpoint_kind": "border_feud",
					"text_key": "history.sect_feud",
					"text_params": {"s1": str(best_a.name), "s2": str(best_b.name)},
				}
			)
			if fp_eid != "":
				news.append(fp_eid)
		else:
			best_a.attitude[bid1] = float(best_a.attitude.get(bid1, 0.0)) - 12.0
			best_b.attitude[aid1] = float(best_b.attitude.get(aid1, 0.0)) - 12.0
		flashpoints.append({
			"kind": "border_feud",
			"year": year,
			"season": season_i,
			"sect_ids": [aid1, bid1],
			"place_id": str(best_a.get("hq_place_id", "")),
			"escalated": aggressive_ok,
		})

	# Flashpoint 2: Prodigy challenge between two unrelated young living cultivators (realm 1..2).
	var prods: Array = []
	for raw_p in db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		var rl: int = int(p.get("realm_index", 0))
		var age_p: float = float(p.get("age", 99.0))
		var psid: String = str(p.get("sect_id", "")).strip_edges()
		if rl >= 1 and rl <= 2 and age_p <= 90.0 and psid != "":
			prods.append(p)
	if prods.size() >= 2:
		prods.sort_custom(func(pa: Dictionary, pb: Dictionary) -> bool:
			var ha: int = int(RngUtils.stable_hash("fp_prod:%s:%s" % [game_seed, str(pa.get("id", ""))]) & 0x7FFFFFFFFFFFFFFF)
			var hb: int = int(RngUtils.stable_hash("fp_prod:%s:%s" % [game_seed, str(pb.get("id", ""))]) & 0x7FFFFFFFFFFFFFFF)
			return ha > hb if ha != hb else str(pa.get("id", "")) < str(pb.get("id", ""))
		)
		var pa_pick: Dictionary = prods[0] as Dictionary
		var pb_pick: Dictionary = {}
		var pid_a: String = str(pa_pick.get("id", ""))
		var sid_a: String = str(pa_pick.get("sect_id", ""))
		var sp_a: String = str(pa_pick.get("spouse_id", ""))
		var mast_a: String = str(pa_pick.get("master_id", ""))
		var par_a: String = str(pa_pick.get("parent_id", ""))
		for k in range(1, mini(prods.size(), 40)):
			var cand: Dictionary = prods[k] as Dictionary
			var pid_c: String = str(cand.get("id", ""))
			if pid_c == "" or pid_c == pid_a or str(cand.get("sect_id", "")) == sid_a:
				continue
			if pid_c == sp_a or pid_c == mast_a or pid_c == par_a:
				continue
			if str(cand.get("spouse_id", "")) == pid_a or str(cand.get("master_id", "")) == pid_a or str(cand.get("parent_id", "")) == pid_a:
				continue
			if not db.tie_between(pid_a, pid_c).is_empty():
				continue
			pb_pick = cand
			break
		if not pb_pick.is_empty():
			var pid_b: String = str(pb_pick.get("id", ""))
			var tie_r: Dictionary = Ties.write_soft(
				gd, db, pid_a, pid_b, "rival", 35, _season_key, {"cause": {"kind": "y1201_flashpoint"}}
			)
			if bool(tie_r.get("ok", false)):
				var mut_a: Dictionary = db.get_record("people", pid_a)
				var mut_b: Dictionary = db.get_record("people", pid_b)
				mut_a["last_feud_year"] = year
				mut_b["last_feud_year"] = year
				db.put("people", mut_a)
				db.put("people", mut_b)
				flashpoints.append({
					"kind": "prodigy_challenge",
					"year": year,
					"season": season_i,
					"person_ids": [pid_a, pid_b],
					"sect_ids": [sid_a, str(pb_pick.get("sect_id", ""))],
					"place_id": str(pa_pick.get("location_id", "")),
				})
	wars_rec["opening_flashpoints"] = flashpoints
	db.put("world", wars_rec)
	return news


static func _tick_organic_great_sect_politics(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	strength: Dictionary,
	year: int,
	season_i: int,
	game_seed: String,
	sect_realm_counts: Dictionary = {}
) -> Array:
	var news: Array = []
	if db == null or gd == null:
		return news
	var base_tuning: Dictionary = organic_macro_tuning(gd, db, game_seed)
	if year < int(base_tuning["min_year"]):
		return news
	var greats: Array = _greats(db)
	if greats.size() < 2:
		return news

	var era_id: String = str(db.peek_record("world", WorldLedgers.WORLD_ID).get("active_era_id", "")).strip_edges()
	var era_turmoil_mult: float = 1.45 if era_id == "warring_sects" else (1.25 if era_id == "demon_tide" else (0.70 if era_id == "great_compact" else 1.0))
	var st_war: float = float(base_tuning["st_war_mult"])
	var st_shatter_rate: float = float(base_tuning["st_shatter_rate"])
	var st_schism_rate: float = float(base_tuning["st_schism_rate"])
	var grace_seasons: int = int(base_tuning["grace_seasons"])
	var shatter_min_mems: int = int(base_tuning["shatter_min_members"])
	var shatter_min_greats: int = int(base_tuning["shatter_min_greats"])
	var first_schism_min_year: int = int(base_tuning["first_schism_min_year"])
	var cur_abs_season: int = year * 4 + season_i

	var r1_info: Dictionary = DynamicAgesEngine.rank1_info(db)
	var r1_id: String = str(r1_info.get("rank1_id", ""))
	var r1_tenure: int = int(r1_info.get("tenure_years", 0))
	var r1_ratio: float = float(r1_info.get("ratio", 1.0))
	var r1_overext_ten: int = int(r1_info.get("overext_tenure_years", 0))
	var total_regs: int = maxi(1, db.count("regions"))
	var ho_cfg: Dictionary = DynamicAgesEngine.hegemon_overextension_config(gd)
	var ho_ratio_thr: float = float(ho_cfg.get("ratio_threshold", 2.0))
	var ho_share_thr: float = float(ho_cfg.get("region_share_threshold", 0.45))
	var ho_ten_thr: int = maxi(1, int(ho_cfg.get("tenure_years_threshold", 40)))
	var ho_upkeep_rate: float = maxf(0.0, float(ho_cfg.get("overreach_upkeep_rate_per_excess_region", 0.008)))
	var ho_upkeep_max: float = clampf(float(ho_cfg.get("overreach_upkeep_max_share", 0.04)), 0.0, 0.15)
	var ho_ten_upkeep_mult: float = maxf(1.0, float(ho_cfg.get("tenure_upkeep_mult", 1.5)))
	var ho_schism_bonus: float = maxf(0.0, float(ho_cfg.get("schism_pressure_bonus", 3.5)))
	var ho_succ_bonus: float = maxf(0.0, float(ho_cfg.get("succession_schism_bonus", 26.0)))
	var ho_steep_ratio_thr: float = float(ho_cfg.get("ratio_steep_threshold", 3.5))
	var ho_steep_schism_bonus: float = maxf(0.0, float(ho_cfg.get("steep_schism_pressure_bonus", 6.5)))
	var ho_steep_cd_y: int = maxi(4, int(ho_cfg.get("steep_schism_cooldown_years", 7)))
	var df_cfg: Dictionary = DynamicAgesEngine.drama_floor_config(gd)
	var df_min_st_war: float = float(df_cfg.get("min_storyteller_war_mult", 0.85))
	var df_quiet_shatter_y: int = maxi(10, int(df_cfg.get("quiet_shatter_years", 28)))
	var df_quiet_shatter_mult: float = maxf(1.0, float(df_cfg.get("quiet_shatter_cp_mult", 1.35)))

	# Precompute held regions, member counts, and Nguyên Anh+ elder counts per Great Sect in O(N).
	var reg_cnt_by_sect: Dictionary = {}
	for raw_r in db.table_view("regions").values():
		if raw_r is Dictionary:
			var rh: String = str((raw_r as Dictionary).get("holder", "")).strip_edges()
			if rh != "":
				reg_cnt_by_sect[rh] = int(reg_cnt_by_sect.get(rh, 0)) + 1

	var mem_cnt_by_sect: Dictionary = {}
	var na_cnt_by_sect: Dictionary = {}
	if not sect_realm_counts.is_empty():
		for sid_rc in sect_realm_counts:
			var arr_rc: Array = sect_realm_counts[sid_rc] as Array
			var tot_rc: int = 0
			var na_rc: int = 0
			for rl_rc in arr_rc.size():
				var cnt_rc: int = int(arr_rc[rl_rc])
				tot_rc += cnt_rc
				if rl_rc >= 3:
					na_rc += cnt_rc
			var sk_rc: String = str(sid_rc).strip_edges()
			if sk_rc != "":
				mem_cnt_by_sect[sk_rc] = tot_rc
				na_cnt_by_sect[sk_rc] = na_rc
	else:
		for raw_p in db.living_raw():
			if raw_p is Dictionary:
				var p: Dictionary = raw_p as Dictionary
				if bool(p.get("alive", false)) and not bool(p.get("is_beast", false)) and not bool(p.get("is_player", false)):
					var psid: String = str(p.get("sect_id", "")).strip_edges()
					if psid != "":
						mem_cnt_by_sect[psid] = int(mem_cnt_by_sect.get(psid, 0)) + 1
						if int(p.get("realm_index", 0)) >= 3:
							na_cnt_by_sect[psid] = int(na_cnt_by_sect.get(psid, 0)) + 1

	var w_rec: Dictionary = db.peek_record("world", WARS)
	var last_global_shatter_y: int = int(w_rec.get("last_organic_shatter_year", -9999))
	var last_global_schism_y: int = int(w_rec.get("last_organic_schism_year", -9999))
	var active_war_w: Dictionary = {}
	var losing_war_opp: Dictionary = {}
	for raw_w in Array(w_rec.get("wars", [])):
		if not (raw_w is Dictionary):
			continue
		var w: Dictionary = raw_w as Dictionary
		var wa: String = str(w.get("a", ""))
		var wd: String = str(w.get("d", ""))
		var ws_v: int = int(w.get("ws", 0))
		active_war_w[wa] = maxf(float(active_war_w.get(wa, 0.0)), float(w.get("w_a", 0.0)))
		active_war_w[wd] = maxf(float(active_war_w.get(wd, 0.0)), float(w.get("w_d", 0.0)))
		if ws_v >= 18:
			losing_war_opp[wd] = wa
		elif ws_v <= -18:
			losing_war_opp[wa] = wd

	var active_great_n: int = greats.size()
	var did_macro_event_this_season: bool = false

	for g_v in greats:
		var s: Dictionary = g_v as Dictionary
		var sid: String = str(s.get("id", ""))
		if sid == "" or str(s.get("status", "")) != "active" or str(s.get("kind", "")) != "great":
			continue
		var n_regs: int = int(reg_cnt_by_sect.get(sid, 0))
		var n_mems: int = int(mem_cnt_by_sect.get(sid, 0))
		var n_na: int = int(na_cnt_by_sect.get(sid, 0))
		var at_war: bool = active_war_w.has(sid)
		var cur_wear: float = float(active_war_w.get(sid, 0.0))
		var st_s: String = str(s.get("state", "steady"))

		# Post-promotion 10-year (40-season) grace guard: newly promoted Great Sects CANNOT shatter
		# during their grace window or while below `shatter_min_members` (50) — stops promote-and-shatter churn!
		var prom_abs: int = -1
		if s.has("promoted_abs_season"):
			prom_abs = int(s.get("promoted_abs_season", -1))
		elif s.has("promoted_year"):
			prom_abs = int(s.get("promoted_year", -1)) * 4
		var is_promoted_great: bool = prom_abs >= 0
		var in_prom_grace: bool = is_promoted_great and (cur_abs_season - prom_abs) < grace_seasons
		var blocked_small_promoted: bool = is_promoted_great and n_mems < shatter_min_mems

		# --- A. Update Organic Collapse / Shatter Pressure ---
		var cp: float = float(s.get("collapse_pressure", 0.0))
		var cp_delta: float = 0.0
		if not in_prom_grace and not blocked_small_promoted:
			if at_war:
				if losing_war_opp.has(sid):
					cp_delta += (7.5 if n_regs <= 1 else 3.0)
				if cur_wear >= 32.0:
					cp_delta += 3.5
				if n_na == 0:
					cp_delta += 6.0
				var s0_v: float = maxf(1.0, float(s.get("s0", 1.0)))
				if float(strength.get(sid, s0_v)) < 0.55 * s0_v:
					cp_delta += 3.0
				if n_regs == 0:
					cp_delta += 40.0
			elif st_s == "collapsing" and st_shatter_rate >= 1.0 and n_regs > 0 and n_mems >= shatter_min_mems:
				cp_delta += 4.0
			if st_s == "collapsing" and at_war:
				cp_delta += 5.0
			elif st_s == "strained" and at_war:
				cp_delta += 1.5
		if cp_delta > 0.0:
			var cp_quiet_boost: float = (
				df_quiet_shatter_mult
				if (st_war >= df_min_st_war and (year - last_global_shatter_y) >= df_quiet_shatter_y)
				else 1.0
			)
			var cp_peace_damp: float = 0.55 if st_shatter_rate <= 0.60 else 1.0
			cp += cp_delta * era_turmoil_mult * st_shatter_rate * cp_quiet_boost * cp_peace_damp
		else:
			cp = maxf(0.0, cp - 2.5 / maxf(0.5, st_shatter_rate))
		s["collapse_pressure"] = cp

		# --- A2. Hegemon Overreach Upkeep (scale without hard region cap; conserved sect -> pool) ---
		var reg_share: float = float(n_regs) / float(total_regs)
		var is_heg_overext: bool = (
			reg_share > ho_share_thr
			or (sid == r1_id and r1_ratio >= ho_ratio_thr)
		)
		if (
			reg_share > ho_share_thr
			and money != null
			and ho_upkeep_rate > 0.0
			and db.has_record(MoneyLedger.TABLE, "pool:" + sid)
		):
			var excess_regs: float = maxf(0.0, float(n_regs) - ho_share_thr * float(total_regs))
			var up_mult: float = ho_ten_upkeep_mult if r1_overext_ten >= ho_ten_thr else 1.0
			var up_share: float = minf(ho_upkeep_max, excess_regs * ho_upkeep_rate * up_mult)
			var s_bal: float = maxf(0.0, money.balance("sect:" + sid))
			if s_bal > 0.0 and up_share > 0.0:
				money.transfer("sect:" + sid, "pool:" + sid, s_bal * up_share, "hegemon_overreach")

		var sh_tuning: Dictionary = organic_macro_tuning(gd, db, game_seed, sid, last_global_shatter_y)
		var shatter_thr: float = (
			float(sh_tuning["shatter_thr_small"]) if n_regs <= 1 else float(sh_tuning["shatter_thr_large"])
		)
		var eff_global_shatter_cd: int = int(sh_tuning["global_shatter_cd"])
		var shatter_cd_ok: bool = (n_regs == 0 and at_war) or (year - last_global_shatter_y) >= eff_global_shatter_cd
		# Peaceful weakened Great Sects (< 50 members or 0 regions outside war) demote cleanly via
		# DynamicAgesEngine (`sect_demoted`) instead of insta-shattering!
		var can_shatter_this: bool = (
			not in_prom_grace
			and not blocked_small_promoted
			and (at_war or n_mems >= shatter_min_mems)
		)
		if (
			not did_macro_event_this_season
			and can_shatter_this
			and shatter_cd_ok
			and (active_great_n >= shatter_min_greats or (n_regs == 0 and at_war))
			and cp >= shatter_thr
		):
			var conq: String = str(losing_war_opp.get(sid, str(s.get("last_war_victor_id", ""))))
			var sh_res: Dictionary = organic_shatter_great_sect(
				gd, db, money, s, conq, year, season_i, game_seed, "military_collapse", sect_realm_counts
			)
			if bool(sh_res.get("ok", false)):
				news.append_array(sh_res.get("events", []) as Array)
				active_great_n -= 1
				last_global_shatter_y = year
				did_macro_event_this_season = true
				continue

		# --- B. Update Organic Great Schism Pressure ---
		var sp: float = float(s.get("schism_pressure", 0.0))
		var cur_lead: String = str(s.get("leader_id", "")).strip_edges()
		var prev_lead: String = str(s.get("_last_schism_leader_id", "")).strip_edges()
		var s_schism_bias: float = schism_seed_bias(game_seed, sid)
		var succession_triggered: bool = false
		if prev_lead != "" and cur_lead != "" and cur_lead != prev_lead and n_na >= 2 and n_regs >= 3:
			# Patriarch succession vacuum with 2+ ambitious Nguyên Anh elders!
			var succ_extra: float = ho_succ_bonus if is_heg_overext else 0.0
			sp += (22.0 + succ_extra) * era_turmoil_mult * st_schism_rate * s_schism_bias
			succession_triggered = true
		s["_last_schism_leader_id"] = cur_lead

		var is_heg_steep: bool = (
			reg_share >= 0.55
			or (sid == r1_id and r1_ratio >= ho_steep_ratio_thr)
		)
		var is_cataclysmic_overext: bool = st_war > 1.3 and ((sid == r1_id and r1_tenure >= 10) or n_regs >= 5)
		var min_schism_mems: int = 90 if is_heg_steep else (120 if (is_cataclysmic_overext or is_heg_overext) else 180)
		var sp_delta: float = 0.0
		if n_regs >= 3 and n_mems >= min_schism_mems:
			# Gentle baseline internal factional drift scaled by per-seed `schism_seed_bias` (`0.65x..1.55x`)
			# so 3-4 region Great Sects with high seed instability overtake larger sects across seeds.
			sp_delta += 0.35
			if sid == r1_id and r1_tenure >= 15:
				sp_delta += 1.1 + minf(1.2, float(r1_tenure - 15) * 0.05)
			if n_regs >= 5:
				sp_delta += 1.2
			elif n_regs >= 4:
				sp_delta += 0.7
			if at_war and cur_wear >= 24.0:
				sp_delta += 1.2
			if st_s == "strained" or st_s == "collapsing":
				sp_delta += 1.2
			# Scale-without-caps Hegemon Overextension internal schism pressure (`ratio >= 2.0` or `> 45%` regions).
			if is_heg_overext:
				var ten_factor: float = 1.4 if r1_overext_ten >= ho_ten_thr else (1.0 + clampf(float(r1_overext_ten) / float(ho_ten_thr), 0.0, 1.0) * 0.4)
				sp_delta += ho_schism_bonus * ten_factor
			# Steeper anti-monopoly fracture drag when a hegemon surpasses `ratio >= 3.5` or `>= 55%` regions.
			if is_heg_steep:
				sp_delta += ho_steep_schism_bonus
			# Cataclysmic anti-monopoly overextension schism pressure (`war_mult > 1.3`):
			# prevents any single hegemon from staying locked at #1 from Y1243 to Y1400!
			if st_war > 1.3:
				if sid == r1_id and r1_tenure >= 10:
					sp_delta += (2.2 + minf(2.8, float(r1_tenure - 10) * 0.15)) * (st_war - 1.0)
				if n_regs >= 5:
					sp_delta += 1.6 * float(n_regs - 4) * (st_war - 1.0)
			# Seed-sensitive internal faction turbulence so different seeds fracture different dynasties.
			var f_h: int = int(RngUtils.stable_hash("schism_turb:%s:%s:%d" % [game_seed, sid, year]) % 100)
			if f_h < 22:
				sp_delta += 0.5
		if sp_delta > 0.0:
			sp += sp_delta * era_turmoil_mult * st_schism_rate * s_schism_bias
		else:
			sp = maxf(0.0, sp - 1.2 / maxf(0.5, st_schism_rate))
		s["schism_pressure"] = sp

		var last_schism_y: int = int(s.get("last_schism_year", -9999))
		var sc_tuning: Dictionary = organic_macro_tuning(gd, db, game_seed, sid, last_schism_y)
		var gsc_tuning: Dictionary = organic_macro_tuning(gd, db, game_seed, "_global", last_global_schism_y)
		var overext_cd: bool = n_regs >= 6 or is_cataclysmic_overext or is_heg_overext
		var eff_global_schism_cd: int = (
			int(gsc_tuning["overext_global_schism_cd"]) if overext_cd else int(gsc_tuning["global_schism_cd"])
		)
		var eff_sect_schism_cd: int = (
			int(sc_tuning["overext_sect_schism_cd"]) if overext_cd else int(sc_tuning["sect_schism_cd"])
		)
		if is_heg_steep:
			eff_global_schism_cd = mini(eff_global_schism_cd, ho_steep_cd_y)
			eff_sect_schism_cd = mini(eff_sect_schism_cd, ho_steep_cd_y)
		var eff_schism_thr: float = float(sc_tuning["schism_thr"])
		var first_open_ok: bool = last_global_schism_y >= 0 or year >= first_schism_min_year
		if (
			not did_macro_event_this_season
			and first_open_ok
			and sp >= eff_schism_thr
			and n_regs >= 3
			and n_mems >= min_schism_mems
			and (year - last_schism_y) >= eff_sect_schism_cd
			and (year - last_global_schism_y) >= eff_global_schism_cd
		):
			var schism_cause: String = "doctrinal_rift"
			if succession_triggered:
				schism_cause = "succession_rift"
			elif sid == r1_id or n_regs >= 5:
				schism_cause = "hegemon_overextension"
			elif at_war and cur_wear >= 24.0:
				schism_cause = "war_exhaustion"
			var sc_res: Dictionary = trigger_organic_great_schism(
				gd, db, money, s, year, season_i, game_seed, sect_realm_counts, schism_cause
			)
			if bool(sc_res.get("ok", false)):
				news.append_array(sc_res.get("events", []) as Array)
				if str(sc_res.get("splinter_kind", "")) == "great":
					active_great_n += 1
				last_global_schism_y = year
				did_macro_event_this_season = true
	return news


## Post-1250 emergent minor-sect collapse and vassal breakaway/suzerain-switch pass
## (Wave 4, Decision D12 Path A). Strictly operates on `kind == "minor"` sects only —
## all Great Sects remain protected from emergent collapse/splinter unless shattered in war.
static func _emergent_minor_politics(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	year: int,
	season_i: int,
	active_opt: Variant = null,
	greats_opt: Variant = null,
	sect_realm_counts: Variant = null
) -> Array:
	last_released_player_sect_id = ""
	var news: Array = []
	if db == null or gd == null:
		return news
	var em_cfg: Dictionary = _emergent_cfg(gd)
	var min_year: int = int(em_cfg.get("start_year", EMERGENT_SECT_MIN_YEAR))
	if year < min_year:
		return news
	var collapse_seasons: int = maxi(1, int(em_cfg.get("collapse_vitality_seasons", EMERGENT_COLLAPSE_SEASONS)))
	var crit_loyalty: float = float(em_cfg.get("splinter_loyalty_threshold", EMERGENT_CRITICAL_LOYALTY))
	var crisis_splinter_seasons: int = maxi(
		1, int(em_cfg.get("splinter_crisis_seasons", EMERGENT_SPLINTER_CRISIS_SEASONS))
	)
	var prolonged_splinter_seasons: int = maxi(
		crisis_splinter_seasons,
		int(em_cfg.get("splinter_prolonged_seasons", EMERGENT_SPLINTER_PROLONGED_SEASONS))
	)
	var active: Array = active_opt as Array if active_opt is Array else _active(db)
	var greats: Array = (
		greats_opt as Array
		if greats_opt is Array
		else active.filter(func(s): return str(s.get("kind", "")) == "great")
	)
	var minors: Array = active.filter(
		func(s): return str(s.get("kind", "")) == "minor" and str(s.get("status", "active")) == "active"
	)
	if minors.is_empty():
		return news

	var total_by_sect := {}
	var seniors_by_sect := {}
	if sect_realm_counts is Dictionary:
		for sid_k in sect_realm_counts as Dictionary:
			var arr: Array = (sect_realm_counts as Dictionary)[sid_k]
			var tot: int = 0
			var sen: int = 0
			for rl in arr.size():
				var cnt: int = int(arr[rl])
				tot += cnt
				if rl >= 1:
					sen += cnt
			total_by_sect[str(sid_k)] = tot
			seniors_by_sect[str(sid_k)] = sen
	else:
		for raw_p in db.living_raw():
			if not (raw_p is Dictionary):
				continue
			var p: Dictionary = raw_p as Dictionary
			if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
				continue
			var psid: String = str(p.get("sect_id", ""))
			if psid == "":
				continue
			total_by_sect[psid] = int(total_by_sect.get(psid, 0)) + 1
			if int(p.get("realm_index", 0)) >= 1:
				seniors_by_sect[psid] = int(seniors_by_sect.get(psid, 0)) + 1

	var player_id: String = db.player_id()
	var player_sid: String = (
		str(db.peek_record("people", player_id).get("sect_id", "")) if player_id != "" else ""
	)
	var now_abs: int = MapChange.abs_season(year, season_i, gd)
	var c: Dictionary = _cfg(gd)

	for s in minors:
		if str(s.get("status", "active")) != "active" or str(s.get("kind", "")) != "minor":
			continue
		var sid: String = str(s.get("id", ""))
		var living_npcs: int = int(total_by_sect.get(sid, 0))
		var living_seniors: int = int(seniors_by_sect.get(sid, 0))
		var player_here: bool = player_sid != "" and player_sid == sid

		# 1. Emergent minor-sect collapse (total extinction OR sustained vitality/elder collapse).
		if living_npcs <= 0 and not player_here:
			news.append_array(_collapse_minor_sect(gd, db, money, s, year, season_i, "Đoạn tuyệt truyền thừa", greats))
			continue
		var vitality_collapsed: bool = (
			living_seniors <= 0
			and (str(s.get("state", "steady")) == "collapsing" or float(s.get("treasury", 0.0)) <= 0.0)
		)
		if vitality_collapsed:
			var streak: int = int(s.get("collapse_vitality_seasons", 0)) + 1
			s["collapse_vitality_seasons"] = streak
			if streak >= collapse_seasons:
				news.append_array(_collapse_minor_sect(gd, db, money, s, year, season_i, "Suy tàn tan rã", greats))
				if player_here:
					player_sid = ""
				continue
		elif int(s.get("collapse_vitality_seasons", 0)) != 0:
			s["collapse_vitality_seasons"] = 0

		# 2. Emergent vassal breakaway / suzerain switch on critically low loyalty during war/crisis.
		var lid: String = str(s.get("lord_id", ""))
		if lid == "":
			continue
		var lord: Dictionary = db.get_record("sects", lid)
		if lord.is_empty() or str(lord.get("status", "active")) != "active":
			continue
		if s.get("wars") is Array and (s.wars as Array).has(lid):
			continue
		var loy: float = float(s.get("loyalty", 60.0))
		if loy <= crit_loyalty:
			var crit_s: int = int(s.get("critical_loyalty_seasons", 0)) + 1
			s["critical_loyalty_seasons"] = crit_s
			var lord_at_war: bool = is_sect_at_war(db, lid)
			var lord_crisis: bool = str(lord.get("state", "steady")) in ["strained", "collapsing"]
			var reg_crisis: bool = false
			var srid: String = str(s.get("region_id", ""))
			if srid != "":
				var rrec: Dictionary = db.peek_record("regions", srid)
				var cp_v: Variant = rrec.get("crisis_pressure", null)
				if cp_v is Dictionary and now_abs < int((cp_v as Dictionary).get("expires_season", -1)):
					reg_crisis = true
			if ((lord_at_war or lord_crisis or reg_crisis) and crit_s >= crisis_splinter_seasons) or crit_s >= prolonged_splinter_seasons:
				news.append_array(_splinter_minor_vassal(gd, db, s, lord, greats, year, season_i, c))
		elif int(s.get("critical_loyalty_seasons", 0)) != 0:
			s["critical_loyalty_seasons"] = 0

	return news


static func _person_dead_or_missing(db: WorldDB, pid: String) -> bool:
	if pid == "" or db == null:
		return true
	var rec: Dictionary = db.peek_record("people", pid)
	return rec.is_empty() or not bool(rec.get("alive", false))


static func _living_sect_representative(db: WorldDB, sect: Dictionary) -> String:
	if db == null or sect.is_empty():
		return ""
	var sid: String = str(sect.get("id", ""))
	var lid: String = str(sect.get("leader_id", ""))
	if lid != "":
		var lrec: Dictionary = db.peek_record("people", lid)
		if not lrec.is_empty() and bool(lrec.get("alive", false)) and not bool(lrec.get("is_player", false)):
			return lid
	var mems: Array = Array(sect.get("members", [])).duplicate()
	mems.sort()
	for raw_m in mems:
		var mid: String = str(raw_m)
		var mrec: Dictionary = db.peek_record("people", mid)
		if not mrec.is_empty() and bool(mrec.get("alive", false)) and not bool(mrec.get("is_player", false)):
			return mid
	if sid != "":
		var fallback: Array = []
		for raw_p in db.living_raw():
			if raw_p is Dictionary:
				var pd: Dictionary = raw_p as Dictionary
				if (
					bool(pd.get("alive", false))
					and not bool(pd.get("is_player", false))
					and not bool(pd.get("is_beast", false))
					and str(pd.get("sect_id", "")) == sid
				):
					fallback.append(str(pd.get("id", "")))
		if not fallback.is_empty():
			fallback.sort()
			return str(fallback[0])
	return ""


static func _collapse_successor_for_place(
	db: WorldDB, pl: Dictionary, fallen_sid: String, active_lord_id: String, greats: Array
) -> String:
	if active_lord_id != "":
		return active_lord_id
	var pl_rid: String = str(pl.get("region_id", ""))
	if pl_rid != "":
		var rrec: Dictionary = db.peek_record("regions", pl_rid)
		if not rrec.is_empty():
			for rk in ["holder", "owner_sect"]:
				var cand: String = str(rrec.get(rk, ""))
				if cand != "" and cand != fallen_sid:
					var srec: Dictionary = db.peek_record("sects", cand)
					if not srec.is_empty() and str(srec.get("status", "active")) == "active":
						return cand
		var reg_greats: Array = []
		for g_v in greats:
			if g_v is Dictionary:
				var g: Dictionary = g_v as Dictionary
				var gid: String = str(g.get("id", ""))
				if gid == "" or gid == fallen_sid or str(g.get("status", "active")) != "active":
					continue
				if str(g.get("region_id", "")) == pl_rid:
					reg_greats.append(gid)
		if not reg_greats.is_empty():
			reg_greats.sort()
			return str(reg_greats[0])
	return ""


static func _collapse_minor_sect(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	s: Dictionary,
	year: int,
	season_i: int,
	cause_str: String,
	greats: Array
) -> Array:
	var sid: String = str(s.get("id", ""))
	if sid == "" or str(s.get("kind", "")) != "minor":
		return []
	var sname: String = str(s.get("name", sid))
	var lid: String = str(s.get("lord_id", ""))
	var lord: Dictionary = db.get_record("sects", lid) if lid != "" else {}
	var active_lord_id: String = lid if (not lord.is_empty() and str(lord.get("status", "active")) == "active") else ""

	# End any active wars involving the collapsing minor sect cleanly.
	var wars_rec: Dictionary = db.get_record("world", WARS)
	if not wars_rec.is_empty() and wars_rec.get("wars") is Array:
		var kept: Array = []
		var changed_wars: bool = false
		for raw_w in wars_rec.wars as Array:
			if raw_w is Dictionary:
				var wd: Dictionary = raw_w as Dictionary
				var wa: String = str(wd.get("a", ""))
				var wd_id: String = str(wd.get("d", ""))
				if wa == sid or wd_id == sid:
					var opp_id: String = wd_id if wa == sid else wa
					var opp: Dictionary = db.get_record("sects", opp_id) if opp_id != "" else {}
					_end_war(db, wd, s, opp, "peace", 0)
					if not opp.is_empty():
						db.put("sects", opp)
					changed_wars = true
					continue
			kept.append(raw_w)
		if changed_wars:
			wars_rec["wars"] = kept
			db.put("world", wars_rec)

	# Conserve treasury via MoneyLedger (Formula H |gap| == 0).
	if money != null:
		var bal: float = maxf(0.0, money.balance("sect:%s" % sid))
		if bal > 0.0:
			var dest: String = ""
			if active_lord_id != "":
				dest = "sect:%s" % active_lord_id
			else:
				var srid: String = str(s.get("region_id", ""))
				var r_holder: String = str(db.peek_record("regions", srid).get("holder", "")) if srid != "" else ""
				if r_holder != "" and db.has_record("sects", r_holder):
					dest = "sect:%s" % r_holder
				elif not greats.is_empty():
					dest = "sect:%s" % str((greats[0] as Dictionary).id)
			if dest != "":
				money.transfer("sect:%s" % sid, dest, bal, "sect_collapse_estate")

	# Safely release remaining living members (including player if any) without soft-locks.
	var released_member_ids := {}
	for raw_p in db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if str(p.get("sect_id", "")) != sid:
			continue
		var pid: String = str(p.get("id", ""))
		released_member_ids[pid] = true
		db.sync_purse(pid)
		p["sect_id"] = ""
		p["sect_rank"] = ""
		if bool(p.get("is_player", false)):
			p["former_sect_id"] = sid
			last_released_player_sect_id = sid
		db.put("people", p)

	# Re-home active or offered quests tied to the collapsed sect when an active suzerain exists;
	# when no active suzerain exists, leave offerer_sect_id intact for QuestService's normal orphan path.
	if active_lord_id != "":
		var lord_rep: String = _living_sect_representative(db, lord)
		for raw_q in db.all("quests"):
			if not (raw_q is Dictionary):
				continue
			var q: Dictionary = raw_q as Dictionary
			var qst: String = str(q.get("state", ""))
			if qst != "active" and qst != "offered":
				continue
			var offer_kind: String = str(q.get("offer_kind", ""))
			var matches_q: bool = (
				str(q.get("offerer_sect_id", "")) == sid
				or (offer_kind == "board" and str(q.get("offerer_id", "")) == sid)
			)
			if not matches_q:
				continue
			q["offerer_sect_id"] = active_lord_id
			if q.has("sect_id") and str(q.get("sect_id", "")) == sid:
				q["sect_id"] = active_lord_id
			var cur_oid: String = str(q.get("offerer_id", ""))
			if offer_kind == "board" or cur_oid == sid:
				q["offerer_id"] = active_lord_id
			var old_root: String = str(q.get("offerer_root_id", ""))
			var rebound_root: bool = false
			if lord_rep != "":
				var root_needs_rebind: bool = (
					old_root == sid
					or released_member_ids.has(old_root)
					or (old_root != "" and _person_dead_or_missing(db, old_root))
					or (offer_kind == "sect" and old_root == "")
				)
				if root_needs_rebind:
					q["offerer_root_id"] = lord_rep
					rebound_root = true
				if offer_kind != "board" and cur_oid != "" and cur_oid != active_lord_id and db.table_of(cur_oid) == "people":
					if released_member_ids.has(cur_oid) or _person_dead_or_missing(db, cur_oid):
						q["offerer_id"] = lord_rep
				if q.has("speaker_id"):
					var spk_id: String = str(q.get("speaker_id", ""))
					if spk_id == "" or spk_id == sid or released_member_ids.has(spk_id) or _person_dead_or_missing(db, spk_id):
						q["speaker_id"] = lord_rep
			if q.get("slots") is Dictionary:
				var slots_d: Dictionary = q.slots as Dictionary
				if str(slots_d.get("offerer_sect", "")) == sid:
					slots_d["offerer_sect"] = active_lord_id
				if rebound_root and old_root != "" and str(slots_d.get("offerer", "")) == old_root:
					slots_d["offerer"] = lord_rep
			if rebound_root and old_root != "" and _person_dead_or_missing(db, old_root) and q.get("plan") is Dictionary:
				var plan_d: Dictionary = q.plan as Dictionary
				if plan_d.get("stages") is Array:
					for raw_st in plan_d.stages as Array:
						if raw_st is Dictionary and str((raw_st as Dictionary).get("target_id", "")) == old_root:
							(raw_st as Dictionary)["target_id"] = lord_rep
			q["rehomed_from_sect"] = sid
			db.put("quests", q)

	# Reassign ALL places held/controlled by the collapsed sect (HQ + outlying holdings),
	# preserving the fallen sect's historical `hq_place_id` reference on `s`.
	var hq_id: String = str(s.get("hq_place_id", ""))
	var any_holder_changed: bool = false
	for raw_pl in db.all("places"):
		if not (raw_pl is Dictionary):
			continue
		var pl: Dictionary = raw_pl as Dictionary
		var before_holder: String = str(pl.get("holder", ""))
		var before_terr: String = str(pl.get("territory", ""))
		var before_sect: String = str(pl.get("sect_id", ""))
		if before_holder != sid and before_terr != sid and before_sect != sid:
			continue
		var pl_id: String = str(pl.get("id", ""))
		var successor_id: String = _collapse_successor_for_place(db, pl, sid, active_lord_id, greats)
		if before_sect == sid:
			pl["sect_id"] = ""
		if before_holder == sid:
			pl["holder"] = successor_id
		if before_terr == sid:
			pl["territory"] = successor_id
		db.put("places", pl)
		if before_holder == sid and before_holder != successor_id:
			any_holder_changed = true
			GreatProjects.on_holder_changed(gd, db, pl_id, before_holder, successor_id, false, year, season_i)
	if any_holder_changed:
		_WorldSimBackend.invalidate_geo_cache(db)
		invalidate_site_v(db)

	var prev_leader_id: String = str(s.get("leader_id", "")).strip_edges()
	s["status"] = "fallen"
	s["state"] = "fallen"
	s["fell_year"] = year
	s["cause"] = cause_str
	s["leader_id"] = ""
	s["members"] = []
	s["wars"] = []
	s["collapse_vitality_seasons"] = 0
	s["critical_loyalty_seasons"] = 0
	db.put("sects", s)
	ProvinceBuildings.invalidate_bills(db)

	var text: String = "Năm %d, %s %s, chính thức diệt vong để lại di chỉ hoang phế." % [year, sname, cause_str.to_lower()]
	var tparams := {
		"year": year,
		"season": season_i,
		"s1": sname,
		"sect_id": sid,
		"cause": cause_str,
	}
	var eid: String = db.log_event(
		year,
		season_i,
		"sect_fallen",
		text,
		[sid, active_lord_id] if active_lord_id != "" else [sid],
		[hq_id] if hq_id != "" else [],
		[],
		{
			"news": true,
			"newsworthy": true,
			"category": "sects",
			"sect_id": sid,
			"emergent_collapse": true,
			"text_key": "history.sect_minor_collapsed",
			"text_params": tparams,
		}
	)
	var out_evs: Array = [eid]
	var succ_eid: String = record_sect_succession_change(
		db, sid, prev_leader_id, "", "sect_dissolution", year, season_i, true, cause_str
	)
	if succ_eid != "":
		out_evs.append(succ_eid)
	return out_evs


static func _splinter_minor_vassal(
	gd: GameData,
	db: WorldDB,
	v: Dictionary,
	lord: Dictionary,
	greats: Array,
	year: int,
	season_i: int,
	c: Dictionary
) -> Array:
	var vid: String = str(v.get("id", ""))
	var lid: String = str(lord.get("id", ""))
	var vname: String = str(v.get("name", vid))
	var lname: String = str(lord.get("name", lid))
	_ensure_sect_politics_fields(v)
	_ensure_sect_politics_fields(lord)

	var seek_att: float = float(c.get("seek_attitude", 20.0))
	var best_rival: Dictionary = {}
	var best_score: float = -INF
	for g_v in greats:
		var g: Dictionary = g_v as Dictionary
		var gid: String = str(g.get("id", ""))
		if gid == "" or gid == lid or str(g.get("status", "active")) != "active":
			continue
		var g_rel: Dictionary = g.get("relation", {}) if g.get("relation") is Dictionary else {}
		var rel_v: String = str(g_rel.get(vid, "peace"))
		if rel_v == "war" or rel_v == "feud":
			continue
		var g_att: Dictionary = g.get("attitude", {}) if g.get("attitude") is Dictionary else {}
		var att_v: float = float(g_att.get(vid, 0.0))
		var att_l: float = float(g_att.get(lid, 0.0))
		var rel_l: String = str(g_rel.get(lid, "peace"))
		var is_rival_lord: bool = rel_l == "war" or rel_l == "feud" or att_l <= -seek_att
		if att_v < seek_att and not is_rival_lord:
			continue
		var sc: float = att_v + (40.0 if is_rival_lord else 0.0) - 0.5 * att_l
		if sc > best_score or (is_equal_approx(sc, best_score) and (best_rival.is_empty() or gid < str(best_rival.get("id", "")))):
			best_score = sc
			best_rival = g

	if not best_rival.is_empty():
		var rid_new: String = str(best_rival.get("id", ""))
		var rname: String = str(best_rival.get("name", rid_new))
		v["former_lord_id"] = lid
		v["lord_id"] = rid_new
		v["loyalty"] = float(c.get("new_lord_loyalty", 50.0))
		v["loyalty_state"] = loyalty_state(gd, float(v.loyalty))
		v["critical_loyalty_seasons"] = 0
		lord.attitude[rid_new] = clampf(float(lord.attitude.get(rid_new, 0.0)) - 15.0, -100.0, 100.0)
		db.put("sects", v)
		db.put("sects", lord)
		var tparams_sw := {"year": year, "season": season_i, "s1": vname, "s2": lname, "s3": rname}
		var eid_sw: String = db.log_event(
			year,
			season_i,
			"vassal_splinter_switch",
			"Năm %d, %s bất mãn ách thống trị của %s, nhân biến loạn tách ra quy phục %s." % [year, vname, lname, rname],
			[vid, lid, rid_new],
			[],
			[],
			{
				"news": true,
				"newsworthy": true,
				"category": "sects",
				"sect_id": vid,
				"text_key": "history.vassal_splinter_switch",
				"text_params": tparams_sw,
			}
		)
		return [eid_sw]

	# No rival suzerain available: break away cleanly into an independent minor sect.
	v["former_lord_id"] = lid
	v["lord_id"] = ""
	v["loyalty"] = 50.0
	v["loyalty_state"] = loyalty_state(gd, float(v.loyalty), false)
	v["critical_loyalty_seasons"] = 0
	lord.attitude[vid] = clampf(float(lord.attitude.get(vid, 0.0)) - 20.0, -100.0, 100.0)
	db.put("sects", v)
	db.put("sects", lord)
	var tparams_ind := {"year": year, "season": season_i, "s1": vname, "s2": lname}
	var eid_ind: String = db.log_event(
		year,
		season_i,
		"vassal_splinter_independent",
		"Năm %d, %s nhân thời biến cố thoát ly khỏi %s, tuyên bố tự lập môn hộ." % [year, vname, lname],
		[vid, lid],
		[],
		[],
		{
			"news": true,
			"newsworthy": true,
			"category": "sects",
			"sect_id": vid,
			"text_key": "history.vassal_splinter_independent",
			"text_params": tparams_ind,
		}
	)
	return [eid_ind]


static func _maybe_rebel(
	gd: GameData,
	db: WorldDB,
	v: Dictionary,
	lord: Dictionary,
	strength: Dictionary,
	year: int,
	season_i: int,
	greats_opt: Variant = null
) -> Array:
	var c: Dictionary = _cfg(gd)
	var backer := {}
	var s_b: float = 0.0
	for b in greats_opt as Array if greats_opt is Array else _greats(db):
		if str(b.id) == str(lord.id):
			continue
		if (
			float(b.attitude.get(str(v.id), 0.0)) >= float(c.backer_attitude)
			and float(b.attitude.get(str(lord.id), 0.0)) <= -float(c.backer_attitude)
		):
			var bs: float = float(strength.get(str(b.id), 0.0))
			if bs > s_b:
				s_b = bs
				backer = b
	var lw_n: int = (lord.wars as Array).size() if lord.get("wars") is Array else 0
	var spare: float = float(strength.get(str(lord.id), 0.0)) / float(lw_n + 1)
	if (
		(float(strength.get(str(v.id), 0.0)) + s_b) / maxf(spare, 1e-9)
		< float(pulls_of(gd, db, v).get("rebel_odds", c.rebel_odds))
	):
		return []
	var rec: Dictionary = db.get_record("world", WARS)
	var war: Dictionary = _open_war(
		rec,
		v,
		lord,
		{"kind": "rebellion", "id": str(v.id), "name": str(v.name), "threshold": int(c.goal_thresholds.vassal)},
		year,
		season_i,
		str(backer.get("id", "")),
		db
	)
	v["loyalty_state"] = "rebelling"
	_grant_leader(gd, db, lord, "embittered", year, season_i)
	return [
		db.log_event(
			year,
			season_i,
			"vassal_rebellion",
			"%s nổi dậy chống %s." % [v.name, lord.name],
			[str(v.id), str(lord.id)],
			[],
			[],
			{
				"war": war.id,
				"newsworthy": true,
				"category": "sects",
				"sect_id": str(v.id),
				"text_key": "history.vassal_rebellion",
				"text_params": {"s1": str(v.name), "s2": str(lord.name)},
			}
		)
	]


# --- Player Sect Diplomacy Actions (FP-72b) -------------------------------------------------------


## Pure read-only check for whether [param sect_id] is currently involved in any active war.
static func is_sect_at_war(db: WorldDB, sect_id: String) -> bool:
	if db == null or sect_id == "":
		return false
	var srec: Dictionary = db.peek_record("sects", sect_id)
	if not srec.is_empty():
		var sw: Variant = srec.get("wars", null)
		if sw is Array and not (sw as Array).is_empty():
			return true
	var wrec: Dictionary = db.peek_record("world", WARS)
	if wrec.is_empty():
		return false
	for raw_w in Array(wrec.get("wars", [])):
		if raw_w is Dictionary:
			var wd: Dictionary = raw_w as Dictionary
			if str(wd.get("a", "")) == sect_id or str(wd.get("d", "")) == sect_id:
				return true
	return false


## Pure read-only list of active wars involving [param sect_id], sorted deterministically by opponent id.
static func active_wars_for(db: WorldDB, sect_id: String) -> Array:
	var out: Array = []
	if db == null or sect_id == "":
		return out
	var seen := {}
	var wrec: Dictionary = db.peek_record("world", WARS)
	if not wrec.is_empty():
		for raw_w in Array(wrec.get("wars", [])):
			if not (raw_w is Dictionary):
				continue
			var wd: Dictionary = raw_w as Dictionary
			var a_id: String = str(wd.get("a", ""))
			var d_id: String = str(wd.get("d", ""))
			if a_id != sect_id and d_id != sect_id:
				continue
			var is_att: bool = a_id == sect_id
			var opp_id: String = d_id if is_att else a_id
			if opp_id == "":
				continue
			seen[opp_id] = true
			var opp: Dictionary = db.peek_record("sects", opp_id)
			var goal: Dictionary = Dictionary(wd.get("goal", {}))
			var raw_ws: int = int(wd.get("ws", 0))
			var w_ord: int = maxi(1, int(wd.get("war_ordinal", 1)))
			out.append(
				{
					"war_id": str(wd.get("id", "")),
					"opponent_id": opp_id,
					"opponent_name": str(opp.get("name", opp_id)),
					"is_attacker": is_att,
					"warscore": raw_ws if is_att else -raw_ws,
					"threshold": maxi(1, int(goal.get("threshold", 30))),
					"opp_weariness": float(wd.get("w_d", 0.0)) if is_att else float(wd.get("w_a", 0.0)),
					"goal_kind": str(goal.get("kind", "")),
					"goal_name": str(goal.get("name", "")),
					"war_ordinal": w_ord,
					"war_ordinal_label": _ordinal_word(w_ord),
				}
			)
	var srec: Dictionary = db.peek_record("sects", sect_id)
	var sw: Variant = srec.get("wars", null) if not srec.is_empty() else null
	if sw is Array:
		for raw_oid in sw as Array:
			var opp_id: String = str(raw_oid)
			if opp_id == "" or seen.has(opp_id):
				continue
			seen[opp_id] = true
			var opp: Dictionary = db.peek_record("sects", opp_id)
			var fb_ord: int = maxi(1, int(pair_war_memory(db, sect_id, opp_id).get("war_count", 1)))
			out.append(
				{
					"war_id": "",
					"opponent_id": opp_id,
					"opponent_name": str(opp.get("name", opp_id)),
					"is_attacker": true,
					"warscore": 0,
					"threshold": 30,
					"opp_weariness": 0.0,
					"goal_kind": "",
					"goal_name": "",
					"war_ordinal": fb_ord,
					"war_ordinal_label": _ordinal_word(fb_ord),
				}
			)
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return str(x.opponent_id) < str(y.opponent_id))
	return out


static func _diplo_cooldown_left(srec: Dictionary, action_id: String, now_abs: int) -> int:
	var cd_v: Variant = srec.get("player_diplo_cd", null)
	if not (cd_v is Dictionary):
		return 0
	var unlock: int = int((cd_v as Dictionary).get(action_id, -999999))
	return maxi(0, unlock - now_abs)


static func _set_diplo_cooldown(srec: Dictionary, action_id: String, unlock_abs: int) -> void:
	if not (srec.get("player_diplo_cd") is Dictionary):
		srec["player_diplo_cd"] = {}
	(srec["player_diplo_cd"] as Dictionary)[action_id] = unlock_abs


static func _find_active_war_record(db: WorldDB, sid_a: String, sid_b: String) -> Dictionary:
	var wrec: Dictionary = db.get_record("world", WARS)
	if wrec.is_empty():
		return {}
	for raw_w in Array(wrec.get("wars", [])):
		if not (raw_w is Dictionary):
			continue
		var wd: Dictionary = raw_w as Dictionary
		var wa: String = str(wd.get("a", ""))
		var wd_id: String = str(wd.get("d", ""))
		if (wa == sid_a and wd_id == sid_b) or (wa == sid_b and wd_id == sid_a):
			return wd
	return {}


static func _pol_cfg_or_disk(gd: GameData) -> Dictionary:
	if gd != null and gd.registry != null and gd.registry.has_file("sects_members"):
		return Dictionary(gd.file("sects_members").get("politics", {}))
	return Dictionary(SectMembers._cfg_or_disk(gd).get("politics", {}))


static func _player_diplo_cfg(gd: GameData) -> Dictionary:
	return Dictionary(_pol_cfg_or_disk(gd).get("player_diplomacy", {}))


static func _resolve_sect(db: WorldDB, sect_key_or_id: String) -> Dictionary:
	if db == null or sect_key_or_id == "":
		return {}
	var direct: Dictionary = db.get_record("sects", sect_key_or_id)
	if not direct.is_empty():
		return direct
	for raw_s in db.all("sects"):
		if raw_s is Dictionary and str((raw_s as Dictionary).get("key", "")) == sect_key_or_id:
			return raw_s as Dictionary
	return {}


static func _now_abs_season(year: int, season_i: int, gd: GameData) -> int:
	if gd != null:
		return MapChange.abs_season(year, season_i, gd)
	return year * 4 + season_i


static func _realm_mult(arr: Array, realm_idx: int, fallback: float = 1.0) -> float:
	if arr.is_empty():
		return fallback
	return float(arr[clampi(realm_idx, 0, arr.size() - 1)])


## Resolves JSON-scaled Spirit Stone cost, Contribution cost, and seasonal cooldown for any player
## sect diplomacy action or strategic Elder/Head lever from `sects_members.json["politics"]["player_diplomacy"]`.
static func diplomacy_costs(gd: GameData, action_id: String, player: Character = null) -> Dictionary:
	var pd: Dictionary = _player_diplo_cfg(gd)
	var r_idx: int = player.realm_index if player != null else 0
	var rank: String = SectMembers.canonical_ladder_rank(player.sect_rank) if player != null else "noi_mon"
	var stone_mult: float = _realm_mult(
		Array(pd.get("realm_stone_mult", [1.0, 1.5, 3.0, 6.0, 12.0])), r_idx, 1.0
	)
	var contrib_mult: float = _realm_mult(
		Array(pd.get("realm_contrib_mult", [1.0, 1.0, 1.0, 1.5, 2.0])), r_idx, 1.0
	)
	var rank_stone_map: Dictionary = Dictionary(
		pd.get("rank_stone_mult", {"ngoai_mon": 1.0, "noi_mon": 1.0, "truong_lao": 1.25, "tong_chu": 1.0})
	)
	var rank_mult: float = float(rank_stone_map.get(rank, 1.0))
	var base_stones: float = 0.0
	var base_contrib: float = 0.0
	var cd: int = 4
	var head_contrib_mult: float = 1.0
	var levers: Dictionary = Dictionary(pd.get("levers", {}))
	match action_id:
		DIPLOMACY_ACTION_TRUCE:
			var tc: Dictionary = Dictionary(pd.get("truce", {}))
			base_stones = float(tc.get("stone_cost", _TRUCE_STONE_COST))
			base_contrib = float(tc.get("contrib_cost", _TRUCE_CONTRIB_COST))
			cd = maxi(1, int(tc.get("cooldown_seasons", _DIPLO_COOLDOWN_TRUCE)))
		DIPLOMACY_ACTION_RALLY:
			var rc: Dictionary = Dictionary(pd.get("rally", {}))
			base_stones = float(rc.get("stone_cost", _RALLY_STONE_COST))
			base_contrib = float(rc.get("contrib_cost", 0))
			cd = maxi(1, int(rc.get("cooldown_seasons", _DIPLO_COOLDOWN_RALLY)))
		DIPLOMACY_ACTION_ENVOY:
			var ec: Dictionary = Dictionary(pd.get("envoy", {}))
			base_stones = float(ec.get("stone_cost", _ENVOY_STONE_COST))
			base_contrib = float(ec.get("contrib_cost", _ENVOY_CONTRIB_COST))
			cd = maxi(1, int(ec.get("cooldown_seasons", _DIPLO_COOLDOWN_ENVOY)))
		LEVER_VASSAL_DECREE:
			var vc: Dictionary = Dictionary(levers.get("vassal_decree", {}))
			base_stones = float(vc.get("soothe_stone_cost", 200))
			base_contrib = float(vc.get("soothe_contrib_cost", 120))
			cd = maxi(1, int(vc.get("cooldown_seasons", 4)))
		LEVER_NUDGE_DIAL:
			var nc: Dictionary = Dictionary(levers.get("nudge_dial", {}))
			base_stones = float(nc.get("stone_cost", 150))
			base_contrib = float(nc.get("contrib_cost", 150))
			cd = maxi(1, int(nc.get("cooldown_seasons", 4)))
			if rank == "tong_chu":
				head_contrib_mult = float(nc.get("head_contrib_mult", 0.5))
		LEVER_PETITION_THIEN_XU:
			var pc: Dictionary = Dictionary(levers.get("petition_thien_xu", {}))
			base_stones = float(pc.get("stone_cost", 300))
			base_contrib = float(pc.get("contrib_cost", 200))
			cd = maxi(1, int(pc.get("cooldown_seasons", 6)))
	return {
		"stone_cost": int(roundf(base_stones * stone_mult * rank_mult)) if base_stones > 0.0 else 0,
		"contrib_cost": int(roundf(base_contrib * contrib_mult * head_contrib_mult)) if base_contrib > 0.0 else 0,
		"cooldown_seasons": cd,
		"realm_stone_mult": stone_mult,
		"realm_contrib_mult": contrib_mult,
		"rank_stone_mult": rank_mult,
	}


static func _truce_willingness(
	sm: SectMembers, player: Character, srec: Dictionary, opp: Dictionary, war_info: Dictionary, gd: GameData = null
) -> Dictionary:
	var rel_ws: int = int(war_info.get("warscore", 0))
	var thr: int = maxi(1, int(war_info.get("threshold", 30)))
	var opp_w: float = float(war_info.get("opp_weariness", 0.0))
	var sid: String = str(srec.get("id", ""))
	var opp_att: float = float(Dictionary(opp.get("attitude", {})).get(sid, 0.0))
	var tc: Dictionary = Dictionary(_player_diplo_cfg(gd).get("truce", {}))
	var head_bonus: float = float(tc.get("rank_bonus_head", 15.0))
	var elder_bonus: float = float(tc.get("rank_bonus_elder", 8.0))
	var canon_rank: String = SectMembers.canonical_ladder_rank(player.sect_rank) if player != null else "noi_mon"
	var rank_bonus: float = head_bonus if canon_rank == "tong_chu" else elder_bonus
	var st_val: float = sm.standing(sid, player.id) if (sm != null and player != null) else 0.0
	var st_bonus: float = clampf(st_val * 0.2, 0.0, 20.0)
	var score: float = float(rel_ws) + opp_w * 0.6 + opp_att * 0.25 + rank_bonus + st_bonus
	var min_ws: int = -int(floor(float(thr) * 0.35))
	var willing: bool = rel_ws >= min_ws and score >= -10.0
	return {"willing": willing, "score": score, "min_ws": min_ws}


static func _rally_warscore_shift(rank: String, gd: GameData = null) -> int:
	var canon: String = SectMembers.canonical_ladder_rank(rank)
	var rc: Dictionary = Dictionary(_player_diplo_cfg(gd).get("rally", {}))
	var base_ws: int = int(rc.get("warscore_base", _RALLY_WARSCORE_BASE))
	if canon == "tong_chu":
		return base_ws + int(rc.get("warscore_head_bonus", 4))
	if canon == "truong_lao":
		return base_ws + int(rc.get("warscore_elder_bonus", 2))
	return base_ws


static func _envoy_attitude_gain(rank: String, gd: GameData = null) -> float:
	var canon: String = SectMembers.canonical_ladder_rank(rank)
	var ec: Dictionary = Dictionary(_player_diplo_cfg(gd).get("envoy", {}))
	var base_att: float = float(ec.get("attitude_base", _ENVOY_ATTITUDE_BASE))
	if canon == "tong_chu":
		return base_att + float(ec.get("attitude_head_bonus", 4.0))
	return base_att


static func _envoy_candidates(db: WorldDB, sid: String, srec: Dictionary, max_count: int = 3) -> Array:
	var out: Array = []
	var rels: Dictionary = Dictionary(srec.get("relation", {}))
	var atts: Dictionary = Dictionary(srec.get("attitude", {}))
	var own_kind: String = str(srec.get("kind", "great"))
	for raw_o in db.all("sects"):
		if not (raw_o is Dictionary):
			continue
		var o: Dictionary = raw_o as Dictionary
		var oid: String = str(o.get("id", ""))
		if oid == "" or oid == sid or str(o.get("status", "active")) != "active":
			continue
		if own_kind == "great" and str(o.get("kind", "")) != "great":
			continue
		var rel: String = str(rels.get(oid, "peace"))
		if rel != "peace" and rel != "truce":
			continue
		var a_to_b: float = float(atts.get(oid, 0.0))
		var b_to_a: float = float(Dictionary(o.get("attitude", {})).get(sid, 0.0))
		var min_att: float = minf(a_to_b, b_to_a)
		if min_att < -25.0:
			continue
		out.append(
			{
				"id": oid,
				"name": str(o.get("name", oid)),
				"relation": rel,
				"attitude": int(roundf(min_att)),
				"a_to_b": a_to_b,
				"b_to_a": b_to_a,
			}
		)
	out.sort_custom(
		func(x: Dictionary, y: Dictionary) -> bool:
			var ax: int = int(x.attitude)
			var ay: int = int(y.attitude)
			if ax != ay:
				return ax > ay
			return str(x.id) < str(y.id)
	)
	if max_count > 0 and out.size() > max_count:
		out.resize(max_count)
	return out


## Pure read-only preview of available Elder/Master & war-front diplomacy actions for [param player]
## inside [param sect_id] at ([param year], [param season_i]). Returns an Array of action DTOs for
## `GameQuery.sect().diplomacy.actions` and `SectWindow` without mutating [param db].
static func player_diplomacy_actions(
	gd: GameData,
	db: WorldDB,
	sm: SectMembers,
	player: Character,
	sect_id: String,
	year: int,
	season_i: int
) -> Array:
	var actions: Array = []
	if gd == null or db == null or sm == null or player == null or sect_id == "" or player.sect_id != sect_id:
		return actions
	var srec: Dictionary = db.peek_record("sects", sect_id)
	if srec.is_empty() or str(srec.get("status", "active")) != "active":
		return actions
	var now_abs: int = MapChange.abs_season(year, season_i, gd)
	var contrib: int = sm.contribution(sect_id, player.id)
	var hostile_self: bool = sm.hostile(sect_id, player.id)
	var canon_rank: String = SectMembers.canonical_ladder_rank(player.sect_rank)
	var wars: Array = active_wars_for(db, sect_id)
	var cfg: Dictionary = _cfg(gd)
	var truce_len: int = maxi(1, int(cfg.get("truce_seasons", 15)))
	var pact_line_v: float = float(cfg.get("pact_line", 40.0))

	if not wars.is_empty():
		var cd_rally: int = _diplo_cooldown_left(srec, DIPLOMACY_ACTION_RALLY, now_abs)
		var cd_truce: int = _diplo_cooldown_left(srec, DIPLOMACY_ACTION_TRUCE, now_abs)
		var rally_shift: int = _rally_warscore_shift(canon_rank, gd)
		var rally_costs: Dictionary = diplomacy_costs(gd, DIPLOMACY_ACTION_RALLY, player)
		var rally_stone_cost: int = int(rally_costs.stone_cost)
		var rally_contrib_cost: int = int(rally_costs.contrib_cost)
		var rc_cfg: Dictionary = Dictionary(_player_diplo_cfg(gd).get("rally", {}))
		var rally_contrib_gain: int = int(rc_cfg.get("contrib_gain", _RALLY_CONTRIB_GAIN))
		var rally_standing_gain: float = float(rc_cfg.get("standing_gain", _RALLY_STANDING_GAIN))
		var truce_costs: Dictionary = diplomacy_costs(gd, DIPLOMACY_ACTION_TRUCE, player)
		var truce_stone_cost: int = int(truce_costs.stone_cost)
		var truce_contrib_cost: int = int(truce_costs.contrib_cost)
		for raw_w in wars:
			var w: Dictionary = raw_w as Dictionary
			var opp_id: String = str(w.opponent_id)
			var opp_name: String = str(w.opponent_name)
			var opp: Dictionary = db.peek_record("sects", opp_id)

			# 1. Rally War Banner (Inner / Elder / Master)
			var rally_cp: Dictionary = can_afford_with_copay(db, sect_id, player, rally_stone_cost, gd, now_abs)
			var rally_ok: bool = true
			var rally_reason: String = ""
			var rally_rparams: Dictionary = {}
			var rally_ok_cp: bool = true
			var rally_reason_cp: String = ""
			var rally_rparams_cp: Dictionary = {}
			if hostile_self:
				rally_ok = false
				rally_reason = "hostile_standing"
				rally_ok_cp = false
				rally_reason_cp = "hostile_standing"
			elif not (canon_rank in _WAR_BANNER_RANKS):
				rally_ok = false
				rally_reason = "rank_required"
				rally_rparams = {"rank": sm.rank_name("noi_mon")}
				rally_ok_cp = false
				rally_reason_cp = "rank_required"
				rally_rparams_cp = rally_rparams
			elif cd_rally > 0:
				rally_ok = false
				rally_reason = "cooldown"
				rally_rparams = {"seasons": cd_rally}
				rally_ok_cp = false
				rally_reason_cp = "cooldown"
				rally_rparams_cp = rally_rparams
			elif rally_contrib_cost > 0 and contrib < rally_contrib_cost:
				rally_ok = false
				rally_reason = "insufficient_contribution"
				rally_rparams = {"need": rally_contrib_cost, "have": contrib}
				rally_ok_cp = false
				rally_reason_cp = "insufficient_contribution"
				rally_rparams_cp = rally_rparams
			else:
				if player.linh_thach < rally_stone_cost:
					rally_ok = false
					rally_reason = "insufficient_stones"
					rally_rparams = {"need": rally_stone_cost, "have": player.linh_thach}
				if not bool(rally_cp.get("ok", false)):
					rally_ok_cp = false
					rally_reason_cp = "insufficient_stones"
					rally_rparams_cp = {
						"need": int(rally_cp.get("player_share", rally_stone_cost)),
						"have": player.linh_thach,
					}
			actions.append(
				{
					"id": DIPLOMACY_ACTION_RALLY,
					"target_sect_id": opp_id,
					"target_sect_name": opp_name,
					"ok": rally_ok,
					"reason": rally_reason,
					"reason_params": rally_rparams,
					"ok_with_copay": rally_ok_cp,
					"reason_with_copay": rally_reason_cp,
					"reason_params_with_copay": rally_rparams_cp,
					"player_share_with_copay": int(rally_cp.get("player_share", rally_stone_cost)),
					"treasury_share_with_copay": int(rally_cp.get("treasury_share", 0)),
					"copay_eligible": bool(rally_cp.get("eligible", false)),
					"cooldown_left": cd_rally,
					"contribution_cost": rally_contrib_cost,
					"stone_cost": rally_stone_cost,
					"min_rank": "noi_mon",
					"min_rank_name": sm.rank_name("noi_mon"),
					"extra": {
						"warscore_shift": rally_shift,
						"contribution_gain": rally_contrib_gain,
						"standing_gain": int(rally_standing_gain),
						"warscore": int(w.warscore),
						"threshold": int(w.threshold),
					},
				}
			)

			# 2. Propose Truce (Elder / Master)
			var will: Dictionary = _truce_willingness(sm, player, srec, opp, w, gd)
			var truce_cp: Dictionary = can_afford_with_copay(db, sect_id, player, truce_stone_cost, gd, now_abs)
			var truce_ok: bool = true
			var truce_reason: String = ""
			var truce_rparams: Dictionary = {}
			var truce_ok_cp: bool = true
			var truce_reason_cp: String = ""
			var truce_rparams_cp: Dictionary = {}
			if hostile_self:
				truce_ok = false
				truce_reason = "hostile_standing"
				truce_ok_cp = false
				truce_reason_cp = "hostile_standing"
			elif not (canon_rank in _ELDER_RANKS):
				truce_ok = false
				truce_reason = "rank_required"
				truce_rparams = {"rank": sm.rank_name("truong_lao")}
				truce_ok_cp = false
				truce_reason_cp = "rank_required"
				truce_rparams_cp = truce_rparams
			elif cd_truce > 0:
				truce_ok = false
				truce_reason = "cooldown"
				truce_rparams = {"seasons": cd_truce}
				truce_ok_cp = false
				truce_reason_cp = "cooldown"
				truce_rparams_cp = truce_rparams
			elif contrib < truce_contrib_cost:
				truce_ok = false
				truce_reason = "insufficient_contribution"
				truce_rparams = {"need": truce_contrib_cost, "have": contrib}
				truce_ok_cp = false
				truce_reason_cp = "insufficient_contribution"
				truce_rparams_cp = truce_rparams
			else:
				if player.linh_thach < truce_stone_cost:
					truce_ok = false
					truce_reason = "insufficient_stones"
					truce_rparams = {"need": truce_stone_cost, "have": player.linh_thach}
				elif not bool(will.willing):
					truce_ok = false
					truce_reason = "truce_rejected_score"
					truce_rparams = {"warscore": int(w.warscore), "min_ws": int(will.min_ws)}
				if not bool(truce_cp.get("ok", false)):
					truce_ok_cp = false
					truce_reason_cp = "insufficient_stones"
					truce_rparams_cp = {
						"need": int(truce_cp.get("player_share", truce_stone_cost)),
						"have": player.linh_thach,
					}
				elif not bool(will.willing):
					truce_ok_cp = false
					truce_reason_cp = "truce_rejected_score"
					truce_rparams_cp = {"warscore": int(w.warscore), "min_ws": int(will.min_ws)}
			actions.append(
				{
					"id": DIPLOMACY_ACTION_TRUCE,
					"target_sect_id": opp_id,
					"target_sect_name": opp_name,
					"ok": truce_ok,
					"reason": truce_reason,
					"reason_params": truce_rparams,
					"ok_with_copay": truce_ok_cp,
					"reason_with_copay": truce_reason_cp,
					"reason_params_with_copay": truce_rparams_cp,
					"player_share_with_copay": int(truce_cp.get("player_share", truce_stone_cost)),
					"treasury_share_with_copay": int(truce_cp.get("treasury_share", 0)),
					"copay_eligible": bool(truce_cp.get("eligible", false)),
					"cooldown_left": cd_truce,
					"contribution_cost": truce_contrib_cost,
					"stone_cost": truce_stone_cost,
					"min_rank": "truong_lao",
					"min_rank_name": sm.rank_name("truong_lao"),
					"extra": {
						"warscore": int(w.warscore),
						"threshold": int(w.threshold),
						"truce_seasons": truce_len,
						"willing": bool(will.willing),
					},
				}
			)
	else:
		# 3. Send Pact Envoy while at peace (Elder / Master)
		var cd_envoy: int = _diplo_cooldown_left(srec, DIPLOMACY_ACTION_ENVOY, now_abs)
		var att_gain: int = int(roundf(_envoy_attitude_gain(canon_rank, gd)))
		var envoy_costs: Dictionary = diplomacy_costs(gd, DIPLOMACY_ACTION_ENVOY, player)
		var envoy_stone_cost: int = int(envoy_costs.stone_cost)
		var envoy_contrib_cost: int = int(envoy_costs.contrib_cost)
		var envoy_cp: Dictionary = can_afford_with_copay(db, sect_id, player, envoy_stone_cost, gd, now_abs)
		for raw_cand in _envoy_candidates(db, sect_id, srec, 3):
			var cand: Dictionary = raw_cand as Dictionary
			var envoy_ok: bool = true
			var envoy_reason: String = ""
			var envoy_rparams: Dictionary = {}
			var envoy_ok_cp: bool = true
			var envoy_reason_cp: String = ""
			var envoy_rparams_cp: Dictionary = {}
			if hostile_self:
				envoy_ok = false
				envoy_reason = "hostile_standing"
				envoy_ok_cp = false
				envoy_reason_cp = "hostile_standing"
			elif not (canon_rank in _ELDER_RANKS):
				envoy_ok = false
				envoy_reason = "rank_required"
				envoy_rparams = {"rank": sm.rank_name("truong_lao")}
				envoy_ok_cp = false
				envoy_reason_cp = "rank_required"
				envoy_rparams_cp = envoy_rparams
			elif cd_envoy > 0:
				envoy_ok = false
				envoy_reason = "cooldown"
				envoy_rparams = {"seasons": cd_envoy}
				envoy_ok_cp = false
				envoy_reason_cp = "cooldown"
				envoy_rparams_cp = envoy_rparams
			elif contrib < envoy_contrib_cost:
				envoy_ok = false
				envoy_reason = "insufficient_contribution"
				envoy_rparams = {"need": envoy_contrib_cost, "have": contrib}
				envoy_ok_cp = false
				envoy_reason_cp = "insufficient_contribution"
				envoy_rparams_cp = envoy_rparams
			else:
				if player.linh_thach < envoy_stone_cost:
					envoy_ok = false
					envoy_reason = "insufficient_stones"
					envoy_rparams = {"need": envoy_stone_cost, "have": player.linh_thach}
				if not bool(envoy_cp.get("ok", false)):
					envoy_ok_cp = false
					envoy_reason_cp = "insufficient_stones"
					envoy_rparams_cp = {
						"need": int(envoy_cp.get("player_share", envoy_stone_cost)),
						"have": player.linh_thach,
					}
			actions.append(
				{
					"id": DIPLOMACY_ACTION_ENVOY,
					"target_sect_id": str(cand.id),
					"target_sect_name": str(cand.name),
					"ok": envoy_ok,
					"reason": envoy_reason,
					"reason_params": envoy_rparams,
					"ok_with_copay": envoy_ok_cp,
					"reason_with_copay": envoy_reason_cp,
					"reason_params_with_copay": envoy_rparams_cp,
					"player_share_with_copay": int(envoy_cp.get("player_share", envoy_stone_cost)),
					"treasury_share_with_copay": int(envoy_cp.get("treasury_share", 0)),
					"copay_eligible": bool(envoy_cp.get("eligible", false)),
					"cooldown_left": cd_envoy,
					"contribution_cost": envoy_contrib_cost,
					"stone_cost": envoy_stone_cost,
					"min_rank": "truong_lao",
					"min_rank_name": sm.rank_name("truong_lao"),
					"extra": {
						"attitude": int(cand.attitude),
						"attitude_gain": att_gain,
						"pact_line": int(roundf(pact_line_v)),
					},
				}
			)
	return actions


## Elder/Master wartime action (FP-72b): spends contribution and Spirit Stones to broker a truce
## with active war opponent [param target_sect_id] when warscore & attitude permit, logging a W10
## `newsworthy` chronicle entry. Deterministic and ADR-0006 clean.
static func propose_truce(
	gd: GameData,
	db: WorldDB,
	sm: SectMembers,
	player: Character,
	target_sect_id: String,
	year: int,
	season_i: int,
	use_treasury_copay: bool = false
) -> Dictionary:
	if gd == null or db == null or sm == null or player == null or player.sect_id == "":
		return {"ok": false, "reason": "not_in_sect", "lines": ["You must belong to a sect to propose a truce."]}
	var sid: String = player.sect_id
	var srec: Dictionary = db.get_record("sects", sid)
	if srec.is_empty() or str(srec.get("status", "active")) != "active":
		return {"ok": false, "reason": "sect_unavailable", "lines": ["Your sect is not active."]}
	if sm.hostile(sid, player.id):
		return {"ok": false, "reason": "hostile_standing", "lines": ["Your sect treats you as hostile."]}
	if not (SectMembers.canonical_ladder_rank(player.sect_rank) in _ELDER_RANKS):
		return {
			"ok": false,
			"reason": "rank_required",
			"lines": ["Proposing a truce requires Elder or Sect Head rank."],
		}
	var now_abs: int = MapChange.abs_season(year, season_i, gd)
	var cd_left: int = _diplo_cooldown_left(srec, DIPLOMACY_ACTION_TRUCE, now_abs)
	if cd_left > 0:
		return {
			"ok": false,
			"reason": "cooldown",
			"cooldown_left": cd_left,
			"lines": ["Truce diplomacy is on cooldown (%d seasons left)." % cd_left],
		}
	var wars: Array = active_wars_for(db, sid)
	if wars.is_empty():
		return {"ok": false, "reason": "not_at_war", "lines": ["Your sect is not currently at war."]}
	var war_info: Dictionary = {}
	for raw_w in wars:
		var wd: Dictionary = raw_w as Dictionary
		if target_sect_id == "" or str(wd.opponent_id) == target_sect_id:
			war_info = wd
			break
	if war_info.is_empty():
		return {"ok": false, "reason": "not_at_war", "lines": ["Your sect is not at war with that faction."]}
	var opp_id: String = str(war_info.opponent_id)
	var opp: Dictionary = db.get_record("sects", opp_id)
	if opp.is_empty() or str(opp.get("status", "active")) != "active":
		return {"ok": false, "reason": "no_target", "lines": ["Target sect is no longer active."]}
	var truce_costs: Dictionary = diplomacy_costs(gd, DIPLOMACY_ACTION_TRUCE, player)
	var truce_contrib_cost: int = int(truce_costs.contrib_cost)
	var truce_stone_cost: int = int(truce_costs.stone_cost)
	var truce_cd: int = int(truce_costs.cooldown_seasons)
	var tc_cfg: Dictionary = Dictionary(_player_diplo_cfg(gd).get("truce", {}))
	var truce_att_gain: float = float(tc_cfg.get("attitude_gain", 8.0))
	var truce_grudge_rel: float = float(tc_cfg.get("grudge_relief", 10.0))
	var contrib: int = sm.contribution(sid, player.id)
	if contrib < truce_contrib_cost:
		return {
			"ok": false,
			"reason": "insufficient_contribution",
			"lines": ["Need %d contribution (have %d)." % [truce_contrib_cost, contrib]],
		}
	var need_player_lt: int = _required_player_stones(gd, db, player, truce_stone_cost, now_abs, use_treasury_copay)
	if player.linh_thach < need_player_lt:
		return {
			"ok": false,
			"reason": "insufficient_stones",
			"lines": ["Need %d Spirit Stones (have %d)." % [need_player_lt, player.linh_thach]],
		}
	var will: Dictionary = _truce_willingness(sm, player, srec, opp, war_info, gd)
	if not bool(will.willing):
		return {
			"ok": false,
			"reason": "truce_rejected_score",
			"lines":
			[
				(
					"%s refuses truce talks while holding the upper hand (warscore %+d)."
					% [str(opp.get("name", opp_id)), int(war_info.warscore)]
				)
			],
		}
	var pay_res: Dictionary = apply_optional_treasury_copay(
		gd, db, player, sid, "truce_envoy", truce_stone_cost, "sect:%s" % opp_id, now_abs, use_treasury_copay
	)
	if not bool(pay_res.get("ok", false)):
		return pay_res
	var mrec: Dictionary = sm.record(sid, player.id)
	mrec["contribution"] = maxi(0, int(mrec.contribution) - truce_contrib_cost)
	var truce_len: int = maxi(1, int(_cfg(gd).get("truce_seasons", 15)))
	var closed: bool = close_scripted_war(db, sid, opp_id, "truce", truce_len, year, season_i)
	if not closed:
		_ensure_sect_politics_fields(srec)
		_ensure_sect_politics_fields(opp)
		_end_war(db, {}, srec, opp, "truce", truce_len)
		_emit_treaty_signed(db, srec, opp, "truce", year, season_i)
	srec = db.get_record("sects", sid)
	opp = db.get_record("sects", opp_id)
	_ensure_sect_politics_fields(srec)
	_ensure_sect_politics_fields(opp)
	srec.attitude[opp_id] = clampf(float(srec.attitude.get(opp_id, 0.0)) + truce_att_gain, -100.0, 100.0)
	opp.attitude[sid] = clampf(float(opp.attitude.get(sid, 0.0)) + truce_att_gain, -100.0, 100.0)
	srec.grudge[opp_id] = clampf(float(srec.grudge.get(opp_id, 0.0)) + truce_grudge_rel, -100.0, 0.0)
	opp.grudge[sid] = clampf(float(opp.grudge.get(sid, 0.0)) + truce_grudge_rel, -100.0, 0.0)
	_set_diplo_cooldown(srec, DIPLOMACY_ACTION_TRUCE, now_abs + truce_cd)
	db.put("sects", srec)
	db.put("sects", opp)
	var s1_name: String = str(srec.get("name", sid))
	var s2_name: String = str(opp.get("name", opp_id))
	var ev_id: String = db.log_event(
		year,
		season_i,
		"sect_truce_brokered",
		"%s đứng ra điều đình, giúp %s và %s ký kết đình chiến %d mùa." % [player.name, s1_name, s2_name, truce_len],
		[player.id, sid, opp_id],
		[],
		[],
		{
			"newsworthy": true,
			"category": "sects",
			"sect_id": sid,
			"text_key": "history.sect_truce_brokered",
			"text_params": {
				"actor": player.name,
				"s1": s1_name,
				"s2": s2_name,
				"seasons": truce_len,
			},
		}
	)
	return {
		"ok": true,
		"action": DIPLOMACY_ACTION_TRUCE,
		"target_sect_id": opp_id,
		"truce_seasons": truce_len,
		"contribution_cost": truce_contrib_cost,
		"stone_cost": truce_stone_cost,
		"copay_used": bool(pay_res.get("copay_used", false)),
		"copay_lt": int(pay_res.get("copay_lt", 0)),
		"player_stone_paid": int(pay_res.get("player_lt", truce_stone_cost)),
		"cooldown_seasons": truce_cd,
		"event_id": ev_id,
		"lines":
		[
			(
				"You brokered a %d-season truce between %s and %s (-%d contribution, -%d Spirit Stones)."
				% [truce_len, s1_name, s2_name, truce_contrib_cost, truce_stone_cost]
			)
		],
	}


## Inner/Elder/Master wartime action (FP-72b): supplies and rallies a frontier sortie against
## active war opponent [param target_sect_id], shifting warscore in the player's sect's favor,
## granting sect contribution & standing, and logging a W10 `newsworthy` chronicle entry.
static func rally_war_banner(
	gd: GameData,
	db: WorldDB,
	sm: SectMembers,
	player: Character,
	target_sect_id: String,
	year: int,
	season_i: int,
	use_treasury_copay: bool = false
) -> Dictionary:
	if gd == null or db == null or sm == null or player == null or player.sect_id == "":
		return {"ok": false, "reason": "not_in_sect", "lines": ["You must belong to a sect to rally the war banner."]}
	var sid: String = player.sect_id
	var srec: Dictionary = db.get_record("sects", sid)
	if srec.is_empty() or str(srec.get("status", "active")) != "active":
		return {"ok": false, "reason": "sect_unavailable", "lines": ["Your sect is not active."]}
	if sm.hostile(sid, player.id):
		return {"ok": false, "reason": "hostile_standing", "lines": ["Your sect treats you as hostile."]}
	if not (SectMembers.canonical_ladder_rank(player.sect_rank) in _WAR_BANNER_RANKS):
		return {
			"ok": false,
			"reason": "rank_required",
			"lines": ["Rallying the war banner requires Inner Disciple rank or above."],
		}
	var now_abs: int = MapChange.abs_season(year, season_i, gd)
	var cd_left: int = _diplo_cooldown_left(srec, DIPLOMACY_ACTION_RALLY, now_abs)
	if cd_left > 0:
		return {
			"ok": false,
			"reason": "cooldown",
			"cooldown_left": cd_left,
			"lines": ["War banner rally is on cooldown (%d seasons left)." % cd_left],
		}
	var wars: Array = active_wars_for(db, sid)
	if wars.is_empty():
		return {"ok": false, "reason": "not_at_war", "lines": ["Your sect is not currently at war."]}
	var war_info: Dictionary = {}
	for raw_w in wars:
		var wd: Dictionary = raw_w as Dictionary
		if target_sect_id == "" or str(wd.opponent_id) == target_sect_id:
			war_info = wd
			break
	if war_info.is_empty():
		return {"ok": false, "reason": "not_at_war", "lines": ["Your sect is not at war with that faction."]}
	var opp_id: String = str(war_info.opponent_id)
	var opp: Dictionary = db.get_record("sects", opp_id)
	if opp.is_empty() or str(opp.get("status", "active")) != "active":
		return {"ok": false, "reason": "target_unavailable", "lines": ["That opposing sect is no longer active."]}
	var rally_costs: Dictionary = diplomacy_costs(gd, DIPLOMACY_ACTION_RALLY, player)
	var rally_stone_cost: int = int(rally_costs.stone_cost)
	var rally_contrib_cost: int = int(rally_costs.contrib_cost)
	var rally_cd: int = int(rally_costs.cooldown_seasons)
	var rc_cfg: Dictionary = Dictionary(_player_diplo_cfg(gd).get("rally", {}))
	var rally_contrib_gain: int = int(rc_cfg.get("contrib_gain", _RALLY_CONTRIB_GAIN))
	var rally_standing_gain: float = float(rc_cfg.get("standing_gain", _RALLY_STANDING_GAIN))
	if rally_contrib_cost > 0 and sm.contribution(sid, player.id) < rally_contrib_cost:
		return {
			"ok": false,
			"reason": "insufficient_contribution",
			"lines": ["Need %d contribution (have %d)." % [rally_contrib_cost, sm.contribution(sid, player.id)]],
		}
	var need_player_lt: int = _required_player_stones(gd, db, player, rally_stone_cost, now_abs, use_treasury_copay)
	if player.linh_thach < need_player_lt:
		return {
			"ok": false,
			"reason": "insufficient_stones",
			"lines": ["Need %d Spirit Stones (have %d)." % [need_player_lt, player.linh_thach]],
		}
	var pay_res: Dictionary = apply_optional_treasury_copay(
		gd, db, player, sid, "war_banner_rally", rally_stone_cost, "sect:%s" % sid, now_abs, use_treasury_copay
	)
	if not bool(pay_res.get("ok", false)):
		return pay_res
	srec = db.get_record("sects", sid)
	var shift: int = _rally_warscore_shift(player.sect_rank, gd)
	var ws_res: Dictionary = apply_war_quest_warscore(db, sid, shift, {"opponent_id": opp_id})
	var new_rel_ws: int = (
		int(ws_res.get("new_ws", clampi(int(war_info.warscore) + shift, -maxi(1, int(war_info.get("threshold", 30))), maxi(1, int(war_info.get("threshold", 30))))))
		if bool(ws_res.get("ok", false))
		else clampi(int(war_info.warscore) + shift, -maxi(1, int(war_info.get("threshold", 30))), maxi(1, int(war_info.get("threshold", 30))))
	)
	var mrec: Dictionary = sm.record(sid, player.id)
	mrec["contribution"] = maxi(0, int(mrec.contribution) - rally_contrib_cost) + rally_contrib_gain
	var st_delta: float = sm.change_standing(sid, player.id, rally_standing_gain)
	_set_diplo_cooldown(srec, DIPLOMACY_ACTION_RALLY, now_abs + rally_cd)
	db.put("sects", srec)
	var s1_name: String = str(srec.get("name", sid))
	var s2_name: String = str(opp.get("name", opp_id))
	var ev_id: String = db.log_event(
		year,
		season_i,
		"sect_war_rally",
		"%s dựng chiến kỳ tiền tuyến cho %s trước %s, xoay chuyển cục diện (+%d chiến tích)." % [player.name, s1_name, s2_name, shift],
		[player.id, sid, opp_id],
		[],
		[],
		{
			"newsworthy": true,
			"category": "sects",
			"sect_id": sid,
			"text_key": "history.sect_war_rally",
			"text_params": {
				"actor": player.name,
				"s1": s1_name,
				"s2": s2_name,
				"shift": shift,
			},
		}
	)
	return {
		"ok": true,
		"action": DIPLOMACY_ACTION_RALLY,
		"target_sect_id": opp_id,
		"warscore_shift": shift,
		"warscore": new_rel_ws,
		"contribution_gain": rally_contrib_gain,
		"standing_gain": st_delta,
		"stone_cost": rally_stone_cost,
		"copay_used": bool(pay_res.get("copay_used", false)),
		"copay_lt": int(pay_res.get("copay_lt", 0)),
		"player_stone_paid": int(pay_res.get("player_lt", rally_stone_cost)),
		"cooldown_seasons": rally_cd,
		"event_id": ev_id,
		"lines":
		[
			(
				"You rallied %s's war banner against %s (warscore %+d, +%d contribution, -%d Spirit Stones)."
				% [s1_name, s2_name, shift, rally_contrib_gain, rally_stone_cost]
			)
		],
	}


## Elder/Master peacetime action (FP-72b): dispatches a diplomatic envoy to friendly/neutral sect
## [param target_sect_id], improving mutual attitude toward a formal Pact (and sealing the Pact
## immediately if both attitudes reach `pact_line`), logging a W10 `newsworthy` chronicle entry.
static func send_pact_envoy(
	gd: GameData,
	db: WorldDB,
	sm: SectMembers,
	player: Character,
	target_sect_id: String,
	year: int,
	season_i: int,
	use_treasury_copay: bool = false
) -> Dictionary:
	if gd == null or db == null or sm == null or player == null or player.sect_id == "":
		return {"ok": false, "reason": "not_in_sect", "lines": ["You must belong to a sect to send a pact envoy."]}
	var sid: String = player.sect_id
	var srec: Dictionary = db.get_record("sects", sid)
	if srec.is_empty() or str(srec.get("status", "active")) != "active":
		return {"ok": false, "reason": "sect_unavailable", "lines": ["Your sect is not active."]}
	if sm.hostile(sid, player.id):
		return {"ok": false, "reason": "hostile_standing", "lines": ["Your sect treats you as hostile."]}
	if not (SectMembers.canonical_ladder_rank(player.sect_rank) in _ELDER_RANKS):
		return {
			"ok": false,
			"reason": "rank_required",
			"lines": ["Dispatching a pact envoy requires Elder or Sect Head rank."],
		}
	if is_sect_at_war(db, sid):
		return {"ok": false, "reason": "at_war", "lines": ["Cannot dispatch pact envoys while your sect is at war."]}
	var now_abs: int = MapChange.abs_season(year, season_i, gd)
	var cd_left: int = _diplo_cooldown_left(srec, DIPLOMACY_ACTION_ENVOY, now_abs)
	if cd_left > 0:
		return {
			"ok": false,
			"reason": "cooldown",
			"cooldown_left": cd_left,
			"lines": ["Pact envoy diplomacy is on cooldown (%d seasons left)." % cd_left],
		}
	var tid: String = target_sect_id
	if tid == "":
		var cands: Array = _envoy_candidates(db, sid, srec, 1)
		if not cands.is_empty():
			tid = str((cands[0] as Dictionary).id)
	if tid == "" or tid == sid:
		return {"ok": false, "reason": "no_target", "lines": ["No eligible peaceful sect to receive an envoy."]}
	var trec: Dictionary = db.get_record("sects", tid)
	if trec.is_empty() or str(trec.get("status", "active")) != "active":
		return {"ok": false, "reason": "no_target", "lines": ["Target sect is not active."]}
	_ensure_sect_politics_fields(srec)
	_ensure_sect_politics_fields(trec)
	var cur_rel: String = str((srec.relation as Dictionary).get(tid, "peace"))
	if cur_rel == "pact":
		return {"ok": false, "reason": "already_pact", "lines": ["Your sect already holds a formal Pact with them."]}
	if cur_rel == "war" or (is_sect_at_war(db, tid) and (srec.wars as Array).has(tid)):
		return {"ok": false, "reason": "at_war", "lines": ["Cannot send a pact envoy to an active war opponent."]}
	var envoy_costs: Dictionary = diplomacy_costs(gd, DIPLOMACY_ACTION_ENVOY, player)
	var envoy_contrib_cost: int = int(envoy_costs.contrib_cost)
	var envoy_stone_cost: int = int(envoy_costs.stone_cost)
	var envoy_cd: int = int(envoy_costs.cooldown_seasons)
	var ec_cfg: Dictionary = Dictionary(_player_diplo_cfg(gd).get("envoy", {}))
	var envoy_grudge_rel: float = float(ec_cfg.get("grudge_relief", 5.0))
	var contrib: int = sm.contribution(sid, player.id)
	if contrib < envoy_contrib_cost:
		return {
			"ok": false,
			"reason": "insufficient_contribution",
			"lines": ["Need %d contribution (have %d)." % [envoy_contrib_cost, contrib]],
		}
	var need_player_lt: int = _required_player_stones(gd, db, player, envoy_stone_cost, now_abs, use_treasury_copay)
	if player.linh_thach < need_player_lt:
		return {
			"ok": false,
			"reason": "insufficient_stones",
			"lines": ["Need %d Spirit Stones (have %d)." % [need_player_lt, player.linh_thach]],
		}
	var pay_res: Dictionary = apply_optional_treasury_copay(
		gd, db, player, sid, "pact_envoy", envoy_stone_cost, "sect:%s" % tid, now_abs, use_treasury_copay
	)
	if not bool(pay_res.get("ok", false)):
		return pay_res
	srec = db.get_record("sects", sid)
	trec = db.get_record("sects", tid)
	_ensure_sect_politics_fields(srec)
	_ensure_sect_politics_fields(trec)
	var mrec: Dictionary = sm.record(sid, player.id)
	mrec["contribution"] = maxi(0, int(mrec.contribution) - envoy_contrib_cost)
	var gain: float = _envoy_attitude_gain(player.sect_rank, gd)
	var new_ab: float = clampf(float((srec.attitude as Dictionary).get(tid, 0.0)) + gain, -100.0, 100.0)
	var new_ba: float = clampf(float((trec.attitude as Dictionary).get(sid, 0.0)) + gain, -100.0, 100.0)
	srec.attitude[tid] = new_ab
	trec.attitude[sid] = new_ba
	srec.grudge[tid] = clampf(float((srec.grudge as Dictionary).get(tid, 0.0)) + envoy_grudge_rel, -100.0, 0.0)
	trec.grudge[sid] = clampf(float((trec.grudge as Dictionary).get(sid, 0.0)) + envoy_grudge_rel, -100.0, 0.0)
	var pact_line_v: float = float(_cfg(gd).get("pact_line", 40.0))
	var pact_sealed: bool = false
	if cur_rel == "peace" and new_ab >= pact_line_v and new_ba >= pact_line_v:
		_set_relation(srec, trec, "pact")
		pact_sealed = true
	_set_diplo_cooldown(srec, DIPLOMACY_ACTION_ENVOY, now_abs + envoy_cd)
	db.put("sects", srec)
	db.put("sects", trec)
	var s1_name: String = str(srec.get("name", sid))
	var s2_name: String = str(trec.get("name", tid))
	var gain_i: int = int(roundf(gain))
	var ev_id: String
	if pact_sealed:
		_emit_treaty_signed(db, srec, trec, "pact", year, season_i)
		ev_id = db.log_event(
			year,
			season_i,
			"sect_pact_envoy_sealed",
			"%s thay mặt %s đi sứ sang %s, chính thức kết thành minh ước." % [player.name, s1_name, s2_name],
			[player.id, sid, tid],
			[],
			[],
			{
				"newsworthy": true,
				"category": "sects",
				"sect_id": sid,
				"text_key": "history.sect_pact_envoy_sealed",
				"text_params": {"actor": player.name, "s1": s1_name, "s2": s2_name},
			}
		)
	else:
		ev_id = db.log_event(
			year,
			season_i,
			"sect_pact_envoy",
			"%s thay mặt %s đi sứ kết giao với %s (+%d hảo cảm)." % [player.name, s1_name, s2_name, gain_i],
			[player.id, sid, tid],
			[],
			[],
			{
				"newsworthy": true,
				"category": "sects",
				"sect_id": sid,
				"text_key": "history.sect_pact_envoy",
				"text_params": {"actor": player.name, "s1": s1_name, "s2": s2_name, "delta": gain_i},
			}
		)
	return {
		"ok": true,
		"action": DIPLOMACY_ACTION_ENVOY,
		"target_sect_id": tid,
		"attitude_gain": gain_i,
		"attitude_ab": new_ab,
		"attitude_ba": new_ba,
		"pact_sealed": pact_sealed,
		"contribution_cost": envoy_contrib_cost,
		"stone_cost": envoy_stone_cost,
		"copay_used": bool(pay_res.get("copay_used", false)),
		"copay_lt": int(pay_res.get("copay_lt", 0)),
		"player_stone_paid": int(pay_res.get("player_lt", envoy_stone_cost)),
		"cooldown_seasons": envoy_cd,
		"event_id": ev_id,
		"lines":
		[
			(
				(
					"Your envoy sealed a formal Pact between %s and %s (-%d contribution, -%d Spirit Stones)."
					% [s1_name, s2_name, envoy_contrib_cost, envoy_stone_cost]
				)
				if pact_sealed
				else (
					"Your envoy improved relations between %s and %s (+%d attitude, -%d contribution, -%d Spirit Stones)."
					% [s1_name, s2_name, gain_i, envoy_contrib_cost, envoy_stone_cost]
				)
			)
		],
	}


# --- War-Quest Warscore Helper & 3 Strategic Elder/Head Levers ------------------------------------


## Applies a war-quest or session-hook warscore shift [param delta] (from [param sect_key]'s perspective)
## to an active war involving [param sect_key] (accepting either sect `id` or sect `key`), clamped cleanly
## within `[-threshold, threshold]`. Optional [param rng_or_meta] may be a Dictionary specifying
## `war_id`, `opponent_id`, or `target_sect_id` to disambiguate multiple active wars.
## Returns `{ok, reason, war_id, sect_id, opponent_id, old_ws, delta_applied, new_ws, threshold}`.
static func apply_war_quest_warscore(
	world_db: WorldDB, sect_key: String, delta: int, rng_or_meta: Variant = null
) -> Dictionary:
	if world_db == null or sect_key == "":
		return {"ok": false, "reason": "invalid_args", "war_id": "", "delta_applied": 0, "new_ws": 0}
	var srec: Dictionary = _resolve_sect(world_db, sect_key)
	var sid: String = str(srec.get("id", "")) if not srec.is_empty() else sect_key
	var wrec: Dictionary = world_db.get_record("world", WARS)
	if wrec.is_empty():
		return {"ok": false, "reason": "not_at_war", "war_id": "", "delta_applied": 0, "new_ws": 0}
	var want_war_id: String = ""
	var want_opp_id: String = ""
	if rng_or_meta is Dictionary:
		var md: Dictionary = rng_or_meta as Dictionary
		want_war_id = str(md.get("war_id", "")).strip_edges()
		var raw_opp: String = str(md.get("opponent_id", md.get("target_sect_id", ""))).strip_edges()
		if raw_opp != "":
			var orec: Dictionary = _resolve_sect(world_db, raw_opp)
			want_opp_id = str(orec.get("id", raw_opp)) if not orec.is_empty() else raw_opp
	var chosen: Dictionary = {}
	for raw_w in Array(wrec.get("wars", [])):
		if not (raw_w is Dictionary):
			continue
		var wd: Dictionary = raw_w as Dictionary
		if bool(wd.get("ended", false)):
			continue
		if wd.has("status") and str(wd.get("status", "active")) != "active":
			continue
		var wa: String = str(wd.get("a", ""))
		var wdef: String = str(wd.get("d", ""))
		if wa != sid and wdef != sid:
			continue
		var opp: String = wdef if wa == sid else wa
		if want_war_id != "" and str(wd.get("id", "")) != want_war_id:
			continue
		if want_opp_id != "" and opp != want_opp_id:
			continue
		chosen = wd
		break
	if chosen.is_empty():
		return {"ok": false, "reason": "not_at_war", "war_id": "", "delta_applied": 0, "new_ws": 0}
	var is_att: bool = str(chosen.get("a", "")) == sid
	var opp_id: String = str(chosen.get("d", "")) if is_att else str(chosen.get("a", ""))
	var thr: int = maxi(1, int(Dictionary(chosen.get("goal", {})).get("threshold", 30)))
	var old_raw: int = int(chosen.get("ws", 0))
	var old_rel: int = old_raw if is_att else -old_raw
	var new_rel: int = clampi(old_rel + delta, -thr, thr)
	var applied: int = new_rel - old_rel
	var new_raw: int = new_rel if is_att else -new_rel
	chosen["ws"] = new_raw
	world_db.put("world", wrec)
	return {
		"ok": true,
		"reason": "",
		"war_id": str(chosen.get("id", "")),
		"sect_id": sid,
		"opponent_id": opp_id,
		"old_ws": old_rel,
		"delta_applied": applied,
		"new_ws": new_rel,
		"raw_ws": new_raw,
		"threshold": thr,
	}


static func _lever_loyalty_state(pol: Dictionary, loy: float, has_lord: bool = true) -> String:
	if not has_lord:
		return "independent"
	if loy >= float(pol.get("loyal_line", 60)):
		return "loyal"
	if loy >= float(pol.get("break_line", 30)):
		return "restless"
	return "defiant"


static func _lever_member_rec(db: WorldDB, sid: String, pid: String) -> Dictionary:
	var id: String = "%s:%s" % [sid, pid]
	var rec: Dictionary = db.get_record(SectMembers.TABLE, id)
	if rec.is_empty():
		rec = {"id": id, "sect": sid, "person": pid, "standing": 0.0, "contribution": 0}
		db.put(SectMembers.TABLE, rec)
	return rec


static func _check_lever_common(
	db: WorldDB, player: Character, lever_id: String, gd: GameData, year: int, season_i: int
) -> Dictionary:
	if db == null or player == null or player.sect_id == "":
		return {"ok": false, "reason": "not_in_sect", "lines": ["You must belong to a sect to issue this decree."]}
	var sid: String = player.sect_id
	var srec: Dictionary = db.get_record("sects", sid)
	if srec.is_empty() or str(srec.get("status", "active")) != "active":
		return {"ok": false, "reason": "sect_unavailable", "lines": ["Your sect is not active."]}
	var canon_rank: String = SectMembers.canonical_ladder_rank(player.sect_rank)
	if not (canon_rank in _ELDER_RANKS):
		return {
			"ok": false,
			"reason": "rank_required",
			"lines": ["Strategic sect levers require Elder or Sect Head rank."],
		}
	var mrec: Dictionary = _lever_member_rec(db, sid, player.id)
	var hostile_thr: float = float(SectMembers._cfg_or_disk(gd).get("hostile_threshold", -30.0))
	if bool(mrec.get("expelled_from_sect", false)) or float(mrec.get("standing", 0.0)) <= hostile_thr:
		return {"ok": false, "reason": "hostile_standing", "lines": ["Your sect treats you as hostile."]}
	var now_abs: int = _now_abs_season(year, season_i, gd)
	var cd_left: int = _diplo_cooldown_left(srec, lever_id, now_abs)
	if cd_left > 0:
		return {
			"ok": false,
			"reason": "cooldown",
			"cooldown_left": cd_left,
			"lines": ["This strategic decree is on cooldown (%d seasons left)." % cd_left],
		}
	return {"ok": true, "srec": srec, "mrec": mrec, "now_abs": now_abs}


## Strategic Elder/Head Lever 1: Issues a vassal decree to [param vassal_sect_key] (`"soothe"` spends
## Contribution + Spirit Stones to raise loyalty; `"press"` extracts emergency tribute into the lord's
## treasury via [MoneyLedger] at the cost of vassal loyalty). Enforces cooldown and zero conservation leak.
static func lever_vassal_decree(
	db: WorldDB,
	player: Character,
	vassal_sect_key: String,
	mode: String,
	gd: GameData = null,
	year: int = 0,
	season_i: int = 0,
	use_treasury_copay: bool = false
) -> Dictionary:
	var chk: Dictionary = _check_lever_common(db, player, LEVER_VASSAL_DECREE, gd, year, season_i)
	if not bool(chk.get("ok", false)):
		return chk
	var clean_mode: String = mode.strip_edges().to_lower()
	if clean_mode != "soothe" and clean_mode != "press":
		return {"ok": false, "reason": "invalid_mode", "lines": ["Vassal decree mode must be 'soothe' or 'press'."]}
	var srec: Dictionary = chk.srec as Dictionary
	var mrec: Dictionary = chk.mrec as Dictionary
	var now_abs: int = int(chk.now_abs)
	var sid: String = str(srec.get("id", ""))
	var vrec: Dictionary = _resolve_sect(db, vassal_sect_key)
	if vrec.is_empty() or str(vrec.get("status", "active")) != "active":
		return {"ok": false, "reason": "no_target", "lines": ["Target vassal sect is not active."]}
	if str(vrec.get("lord_id", "")) != sid:
		return {"ok": false, "reason": "not_vassal", "lines": ["That sect is not a vassal of your sect."]}
	var vid: String = str(vrec.get("id", ""))
	var pol: Dictionary = _pol_cfg_or_disk(gd)
	var pd: Dictionary = Dictionary(pol.get("player_diplomacy", {}))
	var vc: Dictionary = Dictionary(Dictionary(pd.get("levers", {})).get("vassal_decree", {}))
	var costs: Dictionary = diplomacy_costs(gd, LEVER_VASSAL_DECREE, player)
	var cd: int = int(costs.cooldown_seasons)
	var loy_before: float = float(vrec.get("loyalty", 50.0))
	var vname: String = str(vrec.get("name", vid))
	var sname: String = str(srec.get("name", sid))
	if clean_mode == "soothe":
		var contrib_cost: int = int(costs.contrib_cost)
		var stone_cost: int = int(costs.stone_cost)
		var have_cp: int = int(mrec.get("contribution", 0))
		if have_cp < contrib_cost:
			return {
				"ok": false,
				"reason": "insufficient_contribution",
				"lines": ["Need %d contribution (have %d)." % [contrib_cost, have_cp]],
			}
		var need_player_lt: int = _required_player_stones(gd, db, player, stone_cost, now_abs, use_treasury_copay)
		if player.linh_thach < need_player_lt:
			return {
				"ok": false,
				"reason": "insufficient_stones",
				"lines": ["Need %d Spirit Stones (have %d)." % [need_player_lt, player.linh_thach]],
			}
		var pay_res: Dictionary = apply_optional_treasury_copay(
			gd, db, player, sid, "vassal_decree_soothe", stone_cost, "sect:%s" % vid, now_abs, use_treasury_copay
		)
		if not bool(pay_res.get("ok", false)):
			return pay_res
		srec = db.get_record("sects", sid)
		vrec = db.get_record("sects", vid)
		mrec["contribution"] = maxi(0, have_cp - contrib_cost)
		db.put(SectMembers.TABLE, mrec)
		var gain: float = float(vc.get("soothe_loyalty_gain", 15.0))
		var loy_after: float = clampf(loy_before + gain, 0.0, 100.0)
		vrec["loyalty"] = loy_after
		vrec["loyalty_state"] = _lever_loyalty_state(pol, loy_after, true)
		_set_diplo_cooldown(srec, LEVER_VASSAL_DECREE, now_abs + cd)
		db.put("sects", srec)
		db.put("sects", vrec)
		var ev_id: String = db.log_event(
			year,
			season_i,
			"sect_lever_vassal_soothe",
			"%s ban ân chiếu phủ dụ phụ thuộc %s (+%.0f trung thành)." % [player.name, vname, loy_after - loy_before],
			[player.id, sid, vid],
			[],
			[],
			{
				"newsworthy": true,
				"category": "sects",
				"sect_id": sid,
				"text_key": "history.sect_lever_vassal_soothe",
				"text_params": {
					"actor": player.name,
					"vassal": vname,
					"delta": int(roundf(loy_after - loy_before)),
				},
			}
		)
		return {
			"ok": true,
			"lever": LEVER_VASSAL_DECREE,
			"mode": "soothe",
			"vassal_id": vid,
			"loyalty_before": loy_before,
			"loyalty_after": loy_after,
			"loyalty_state": str(vrec["loyalty_state"]),
			"contrib_cost": contrib_cost,
			"stone_cost": stone_cost,
			"copay_used": bool(pay_res.get("copay_used", false)),
			"copay_lt": int(pay_res.get("copay_lt", 0)),
			"player_stone_paid": int(pay_res.get("player_lt", stone_cost)),
			"cooldown_seasons": cd,
			"event_id": ev_id,
			"lines":
			[
				(
					"Soothe decree sent to %s (loyalty %.0f -> %.0f, -%d contribution, -%d Spirit Stones)."
					% [vname, loy_before, loy_after, contrib_cost, stone_cost]
				)
			],
		}
	# mode == "press"
	var frac: float = clampf(float(vc.get("press_tribute_frac", 0.15)), 0.01, 0.5)
	var max_trib: float = maxf(0.0, float(vc.get("press_tribute_max", 2500.0)))
	var v_tr: float = maxf(0.0, float(vrec.get("treasury", 0.0)))
	var want_amt: float = floorf(minf(max_trib, v_tr * frac))
	var moved: float = 0.0
	if want_amt > 0.0:
		moved = MoneyLedger.new(db, player).transfer("sect:%s" % vid, "sect:%s" % sid, want_amt, "vassal_decree_press")
	var loss: float = float(vc.get("press_loyalty_loss", 15.0))
	var loy_after: float = clampf(loy_before - loss, 0.0, 100.0)
	vrec["loyalty"] = loy_after
	vrec["loyalty_state"] = _lever_loyalty_state(pol, loy_after, true)
	_set_diplo_cooldown(srec, LEVER_VASSAL_DECREE, now_abs + cd)
	db.put("sects", srec)
	db.put("sects", vrec)
	var ev_id: String = db.log_event(
		year,
		season_i,
		"sect_lever_vassal_press",
		"%s thúc ép phụ thuộc %s nộp gấp %.0f linh thạch vào khố %s." % [player.name, vname, moved, sname],
		[player.id, sid, vid],
		[],
		[],
		{
			"newsworthy": true,
			"category": "sects",
			"sect_id": sid,
			"text_key": "history.sect_lever_vassal_press",
			"text_params": {
				"actor": player.name,
				"vassal": vname,
				"amount": int(roundf(moved)),
				"sect": sname,
			},
		}
	)
	return {
		"ok": true,
		"lever": LEVER_VASSAL_DECREE,
		"mode": "press",
		"vassal_id": vid,
		"tribute_collected": moved,
		"loyalty_before": loy_before,
		"loyalty_after": loy_after,
		"loyalty_state": str(vrec["loyalty_state"]),
		"cooldown_seasons": cd,
		"event_id": ev_id,
		"lines":
		[
			(
				"Pressed %s for emergency tribute (+%.0f LT to %s treasury; loyalty %.0f -> %.0f)."
				% [vname, moved, sname, loy_before, loy_after]
			)
		],
	}


## Strategic Elder/Head Lever 2: Nudges one of the sect's 5 stance dials (`tax`, `expansion`, `openness`,
## `war_readiness`, `recruitment`) by +1 or -1 within existing bounds (including Compact Keeper's
## `expansion_max` cap), on seasonal cooldown.
static func lever_nudge_dial(
	db: WorldDB,
	player: Character,
	dial_key: String,
	direction: int,
	gd: GameData = null,
	year: int = 0,
	season_i: int = 0,
	use_treasury_copay: bool = false
) -> Dictionary:
	var chk: Dictionary = _check_lever_common(db, player, LEVER_NUDGE_DIAL, gd, year, season_i)
	if not bool(chk.get("ok", false)):
		return chk
	var step: int = 1 if direction > 0 else (-1 if direction < 0 else 0)
	if step == 0:
		return {"ok": false, "reason": "invalid_direction", "lines": ["Direction must be +1 or -1."]}
	var pol: Dictionary = _pol_cfg_or_disk(gd)
	var pd: Dictionary = Dictionary(pol.get("player_diplomacy", {}))
	var nc: Dictionary = Dictionary(Dictionary(pd.get("levers", {})).get("nudge_dial", {}))
	var allowed: Array = Array(nc.get("allowed_dials", ["tax", "expansion", "openness", "war_readiness", "recruitment"]))
	if not allowed.has(dial_key):
		return {"ok": false, "reason": "invalid_dial", "lines": ["Unknown sect dial '%s'." % dial_key]}
	var srec: Dictionary = chk.srec as Dictionary
	var mrec: Dictionary = chk.mrec as Dictionary
	var now_abs: int = int(chk.now_abs)
	var sid: String = str(srec.get("id", ""))
	if not (srec.get("dials") is Dictionary) or (srec["dials"] as Dictionary).is_empty():
		srec["dials"] = SectMembers.starting_dials_for_sect(gd, srec)
	var dials: Dictionary = srec["dials"] as Dictionary
	var ck_exp_max: int = clampi(int(Dictionary(pol.get("compact_keeper", {})).get("expansion_max", 1)), 0, 4)
	var cap_hi: int = ck_exp_max if (_is_compact_keeper(srec) and dial_key == "expansion") else 4
	var cur: int = int(dials.get(dial_key, 2))
	var nv: int = clampi(cur + step, 0, cap_hi)
	if nv == cur:
		return {
			"ok": false,
			"reason": "dial_at_bound",
			"dial": dial_key,
			"value": cur,
			"bound": cap_hi if step > 0 else 0,
			"lines": ["Dial '%s' is already at its limit (%d)." % [dial_key, cur]],
		}
	var costs: Dictionary = diplomacy_costs(gd, LEVER_NUDGE_DIAL, player)
	var contrib_cost: int = int(costs.contrib_cost)
	var stone_cost: int = int(costs.stone_cost)
	var cd: int = int(costs.cooldown_seasons)
	var have_cp: int = int(mrec.get("contribution", 0))
	if have_cp < contrib_cost:
		return {
			"ok": false,
			"reason": "insufficient_contribution",
			"lines": ["Need %d contribution (have %d)." % [contrib_cost, have_cp]],
		}
	var need_player_lt: int = _required_player_stones(gd, db, player, stone_cost, now_abs, use_treasury_copay)
	if player.linh_thach < need_player_lt:
		return {
			"ok": false,
			"reason": "insufficient_stones",
			"lines": ["Need %d Spirit Stones (have %d)." % [need_player_lt, player.linh_thach]],
		}
	var pay_res: Dictionary = apply_optional_treasury_copay(
		gd, db, player, sid, "sect_dial_nudge", stone_cost, "sect:%s" % sid, now_abs, use_treasury_copay
	)
	if not bool(pay_res.get("ok", false)):
		return pay_res
	srec = db.get_record("sects", sid)
	mrec["contribution"] = maxi(0, have_cp - contrib_cost)
	db.put(SectMembers.TABLE, mrec)
	dials[dial_key] = nv
	srec["dials"] = dials
	var bias_map: Dictionary = (
		(srec["dial_bias"] as Dictionary).duplicate(true)
		if srec.get("dial_bias") is Dictionary
		else {}
	)
	var bias_dur: int = maxi(1, int(nc.get("bias_duration_seasons", 8)))
	bias_map[dial_key] = {"dir": step, "expires_season": now_abs + bias_dur}
	srec["dial_bias"] = bias_map
	_set_diplo_cooldown(srec, LEVER_NUDGE_DIAL, now_abs + cd)
	db.put("sects", srec)
	var sname: String = str(srec.get("name", sid))
	var ev_id: String = db.log_event(
		year,
		season_i,
		"sect_lever_nudge_dial",
		"%s nghị sự trong %s, điều chỉnh %s từ %d sang %d." % [player.name, sname, dial_key, cur, nv],
		[player.id, sid],
		[],
		[],
		{
			"newsworthy": true,
			"category": "sects",
			"sect_id": sid,
			"text_key": "history.sect_lever_nudge_dial",
			"text_params": {
				"actor": player.name,
				"sect": sname,
				"dial": dial_key,
				"old": cur,
				"new": nv,
			},
		}
	)
	return {
		"ok": true,
		"lever": LEVER_NUDGE_DIAL,
		"dial": dial_key,
		"old_value": cur,
		"new_value": nv,
		"bias_expires_season": now_abs + bias_dur,
		"contrib_cost": contrib_cost,
		"stone_cost": stone_cost,
		"copay_used": bool(pay_res.get("copay_used", false)),
		"copay_lt": int(pay_res.get("copay_lt", 0)),
		"player_stone_paid": int(pay_res.get("player_lt", stone_cost)),
		"cooldown_seasons": cd,
		"event_id": ev_id,
		"lines":
		[
			(
				"Adjusted %s's %s stance from %d to %d (-%d contribution, -%d Spirit Stones)."
				% [sname, dial_key, cur, nv, contrib_cost, stone_cost]
			)
		],
	}


static func _find_compact_keeper_sect(db: WorldDB) -> Dictionary:
	for raw_s in db.all("sects"):
		if not (raw_s is Dictionary):
			continue
		var s: Dictionary = raw_s as Dictionary
		if str(s.get("status", "active")) != "active":
			continue
		if _is_compact_keeper(s) or str(s.get("key", "")) == "thien_xu":
			return s
	return {}


## Strategic Elder/Head Lever 3: Petitions Thiên Xu Tông (the Compact Keeper) against an aggressor sect
## [param target_sect_key] whose `compact_breach >= 1.5`, boosting its breach past intervention threshold
## and souring Keeper attitude to accelerate compact enforcement. Enforces cooldown & zero conservation leak.
static func lever_petition_thien_xu(
	db: WorldDB,
	player: Character,
	target_sect_key: String,
	gd: GameData = null,
	year: int = 0,
	season_i: int = 0,
	use_treasury_copay: bool = false
) -> Dictionary:
	var chk: Dictionary = _check_lever_common(db, player, LEVER_PETITION_THIEN_XU, gd, year, season_i)
	if not bool(chk.get("ok", false)):
		return chk
	var srec: Dictionary = chk.srec as Dictionary
	var mrec: Dictionary = chk.mrec as Dictionary
	var now_abs: int = int(chk.now_abs)
	var sid: String = str(srec.get("id", ""))
	var trec: Dictionary = _resolve_sect(db, target_sect_key)
	if trec.is_empty() or str(trec.get("status", "active")) != "active":
		return {"ok": false, "reason": "no_target", "lines": ["Target sect is not active."]}
	var tid: String = str(trec.get("id", ""))
	if tid == sid:
		return {"ok": false, "reason": "cannot_target_self", "lines": ["You cannot petition against your own sect."]}
	if str(trec.get("kind", "")) != "great":
		return {
			"ok": false,
			"reason": "not_great_sect",
			"lines": ["Thiên Xu Tông only enforces the Great Compact against Great Sects."],
		}
	if _is_compact_keeper(trec):
		return {"ok": false, "reason": "cannot_target_keeper", "lines": ["You cannot petition Thiên Xu Tông against itself."]}
	var keeper: Dictionary = _find_compact_keeper_sect(db)
	if keeper.is_empty():
		return {"ok": false, "reason": "no_compact_keeper", "lines": ["Thiên Xu Tông is not active to hear your petition."]}
	var kid: String = str(keeper.get("id", ""))
	var k_rel: String = str(Dictionary(keeper.get("relation", {})).get(tid, "peace"))
	var t_rel: String = str(Dictionary(trec.get("relation", {})).get(kid, "peace"))
	var k_wars: Array = Array(keeper.get("wars", []))
	var t_wars: Array = Array(trec.get("wars", []))
	if k_rel == "war" or t_rel == "war" or k_wars.has(tid) or t_wars.has(kid):
		return {
			"ok": false,
			"reason": "already_at_war",
			"lines": ["Thiên Xu Tông is already at war with %s." % str(trec.get("name", tid))],
		}
	if (
		k_rel == "truce"
		or t_rel == "truce"
		or int(Dictionary(keeper.get("truce", {})).get(tid, 0)) > 0
		or int(Dictionary(trec.get("truce", {})).get(kid, 0)) > 0
	):
		return {
			"ok": false,
			"reason": "under_truce",
			"lines": ["Thiên Xu Tông currently holds a truce with %s." % str(trec.get("name", tid))],
		}
	var pol: Dictionary = _pol_cfg_or_disk(gd)
	var pd: Dictionary = Dictionary(pol.get("player_diplomacy", {}))
	var pc: Dictionary = Dictionary(Dictionary(pd.get("levers", {})).get("petition_thien_xu", {}))
	var min_breach: float = float(pc.get("min_target_breach", 1.5))
	var br: float = float(trec.get("compact_breach", 0.0))
	if br + 1e-9 < min_breach:
		return {
			"ok": false,
			"reason": "insufficient_breach",
			"compact_breach": br,
			"required_breach": min_breach,
			"lines": ["Target's compact breach (%.2f) is below the petition threshold (%.2f)." % [br, min_breach]],
		}
	var costs: Dictionary = diplomacy_costs(gd, LEVER_PETITION_THIEN_XU, player)
	var contrib_cost: int = int(costs.contrib_cost)
	var stone_cost: int = int(costs.stone_cost)
	var cd: int = int(costs.cooldown_seasons)
	var have_cp: int = int(mrec.get("contribution", 0))
	if have_cp < contrib_cost:
		return {
			"ok": false,
			"reason": "insufficient_contribution",
			"lines": ["Need %d contribution (have %d)." % [contrib_cost, have_cp]],
		}
	var need_player_lt: int = _required_player_stones(gd, db, player, stone_cost, now_abs, use_treasury_copay)
	if player.linh_thach < need_player_lt:
		return {
			"ok": false,
			"reason": "insufficient_stones",
			"lines": ["Need %d Spirit Stones (have %d)." % [need_player_lt, player.linh_thach]],
		}
	var pay_res: Dictionary = apply_optional_treasury_copay(
		gd, db, player, sid, "petition_thien_xu", stone_cost, "sect:%s" % kid, now_abs, use_treasury_copay
	)
	if not bool(pay_res.get("ok", false)):
		return pay_res
	srec = db.get_record("sects", sid)
	keeper = db.get_record("sects", kid)
	mrec["contribution"] = maxi(0, have_cp - contrib_cost)
	db.put(SectMembers.TABLE, mrec)
	_ensure_sect_politics_fields(keeper)
	_ensure_sect_politics_fields(trec)
	var boost: float = float(pc.get("breach_boost", 0.75))
	var att_pen: float = float(pc.get("attitude_penalty", -10.0))
	var new_br: float = br + boost
	trec["compact_breach"] = new_br
	trec["compact_petitioned_by"] = sid
	trec["compact_petition_season"] = now_abs
	keeper.attitude[tid] = clampf(float((keeper.attitude as Dictionary).get(tid, 0.0)) + att_pen, -100.0, 100.0)
	trec.attitude[sid] = clampf(float((trec.attitude as Dictionary).get(sid, 0.0)) + att_pen, -100.0, 100.0)
	_set_diplo_cooldown(srec, LEVER_PETITION_THIEN_XU, now_abs + cd)
	db.put("sects", srec)
	db.put("sects", trec)
	db.put("sects", keeper)
	var intervene_thr: float = float(Dictionary(pol.get("compact_keeper", {})).get("compact_intervene_breach", 2.0))
	var kname: String = str(keeper.get("name", kid))
	var tname: String = str(trec.get("name", tid))
	var ev_id: String = db.log_event(
		year,
		season_i,
		"sect_lever_petition_thien_xu",
		"%s dâng sớ lên %s tố cáo %s vi phạm minh ước (mức vi phạm %.2f -> %.2f)." % [player.name, kname, tname, br, new_br],
		[player.id, sid, kid, tid],
		[],
		[],
		{
			"newsworthy": true,
			"category": "sects",
			"sect_id": sid,
			"text_key": "history.sect_lever_petition_thien_xu",
			"text_params": {
				"actor": player.name,
				"keeper": kname,
				"target": tname,
				"before": "%.2f" % br,
				"after": "%.2f" % new_br,
			},
		}
	)
	var readiness: Dictionary = thien_xu_petition_readiness(gd, db, tid)
	return {
		"ok": true,
		"lever": LEVER_PETITION_THIEN_XU,
		"target_sect_id": tid,
		"keeper_sect_id": kid,
		"breach_before": br,
		"breach_after": new_br,
		"intervene_threshold": intervene_thr,
		"enforcement_primed": new_br >= intervene_thr,
		"strength_ratio": float(readiness.get("strength_ratio", 0.0)),
		"outmatched": bool(readiness.get("outmatched", false)),
		"ready_to_intervene": bool(readiness.get("ready_to_intervene", false)),
		"warning_flag": bool(readiness.get("warning_flag", false)),
		"warning_reason": str(readiness.get("warning_reason", "")),
		"contrib_cost": contrib_cost,
		"stone_cost": stone_cost,
		"copay_used": bool(pay_res.get("copay_used", false)),
		"copay_lt": int(pay_res.get("copay_lt", 0)),
		"player_stone_paid": int(pay_res.get("player_lt", stone_cost)),
		"cooldown_seasons": cd,
		"event_id": ev_id,
		"lines":
		[
			(
				"Petitioned %s against %s (compact breach %.2f -> %.2f; -%d contribution, -%d Spirit Stones)."
				% [kname, tname, br, new_br, contrib_cost, stone_cost]
			)
		],
	}


static func _sovereign_cfg(gd: GameData) -> Dictionary:
	var pd: Dictionary = _player_diplo_cfg(gd)
	var raw: Variant = pd.get("sovereign_steering", null)
	return raw as Dictionary if raw is Dictionary else {}


static func _is_player_sect_head(player: Character, srec: Dictionary) -> bool:
	if player == null or srec.is_empty():
		return false
	return (
		SectMembers.canonical_ladder_rank(player.sect_rank) == "tong_chu"
		or str(srec.get("leader_id", "")) == player.id
	)


## Head-only sovereign lever (`tong_chu` Sovereign Steering — Council D5b):
## pins 1 Top-5 Wonder (`pin_kind == "wonder"`) or `SectWorks` focus (`pin_kind == "work"`) on the sect record
## (`pinned_wonder_id` / `pinned_work_key`), or clears with `pin_kind == "clear"`.
static func pin_sovereign_priority(
	gd: GameData,
	db: WorldDB,
	player: Character,
	pin_kind: String,
	target_id: String,
	year: int = 0,
	season_i: int = 0
) -> Dictionary:
	if gd == null or db == null or player == null or player.sect_id == "":
		return {"ok": false, "reason": "no_sect", "lines": ["You must belong to an active sect."]}
	var srec: Dictionary = db.get_record("sects", player.sect_id)
	if srec.is_empty() or str(srec.get("status", "active")) != "active":
		return {"ok": false, "reason": "sect_inactive", "lines": ["Your sect is no longer active."]}
	if not _is_player_sect_head(player, srec):
		return {
			"ok": false,
			"reason": "requires_tong_chu",
			"lines": ["Only the Sect Head (Tông Chủ) may decree a sovereign priority."],
		}
	var k_norm: String = pin_kind.strip_edges().to_lower()
	var tid: String = target_id.strip_edges()
	match k_norm:
		"wonder", "great_project":
			if tid == "":
				return {"ok": false, "reason": "missing_target", "lines": ["Specify a Wonder id to pin."]}
			srec["pinned_wonder_id"] = tid
			srec["pinned_work_key"] = ""
		"work", "sect_work", "sect_works":
			if tid == "":
				return {"ok": false, "reason": "missing_target", "lines": ["Specify a SectWorks key to pin."]}
			srec["pinned_work_key"] = tid
			srec["pinned_wonder_id"] = ""
		"clear", "none":
			srec["pinned_wonder_id"] = ""
			srec["pinned_work_key"] = ""
		_:
			return {"ok": false, "reason": "invalid_pin_kind", "lines": ["Unknown sovereign pin kind '%s'." % pin_kind]}
	srec["pinned_priority_season"] = _now_abs_season(year, season_i, gd)
	db.put("sects", srec)
	return {
		"ok": true,
		"sect_id": str(srec.id),
		"pin_kind": k_norm,
		"pinned_wonder_id": str(srec.get("pinned_wonder_id", "")),
		"pinned_work_key": str(srec.get("pinned_work_key", "")),
		"lines": ["Decreed sovereign sect priority (%s: %s)." % [k_norm, tid if tid != "" else "cleared"]],
	}


## Pure read of a sect's pinned sovereign Wonder / SectWorks focus (`pinned_wonder_id`, `pinned_work_key`).
static func get_sovereign_priority(db: WorldDB, sect_id: String) -> Dictionary:
	if db == null or sect_id == "":
		return {"pinned_wonder_id": "", "pinned_work_key": ""}
	var srec: Dictionary = db.peek_record("sects", sect_id)
	return {
		"pinned_wonder_id": str(srec.get("pinned_wonder_id", "")),
		"pinned_work_key": str(srec.get("pinned_work_key", "")),
	}


## Pure quote for `tong_chu` Conserved Treasury Co-Pay (`<= 1/year`, `>= 25%` treasury solvency floor, zero minting).
static func sovereign_treasury_copay_quote(
	gd: GameData, db: WorldDB, player: Character, total_stone_cost: int, now_abs: int
) -> Dictionary:
	var cost: int = maxi(0, total_stone_cost)
	var base_out := {
		"eligible": false,
		"reason": "not_eligible",
		"copay_lt": 0,
		"player_lt": cost,
		"total_lt": cost,
		"treasury": 0.0,
		"solvency_floor": 0.0,
		"next_eligible_season": 0,
	}
	if db == null or player == null or player.sect_id == "":
		base_out["reason"] = "no_sect"
		return base_out
	var srec: Dictionary = db.peek_record("sects", player.sect_id)
	if srec.is_empty() or str(srec.get("status", "active")) != "active":
		base_out["reason"] = "sect_inactive"
		return base_out
	if not _is_player_sect_head(player, srec):
		base_out["reason"] = "requires_tong_chu"
		return base_out
	var scfg: Dictionary = _sovereign_cfg(gd)
	var share: float = clampf(float(scfg.get("treasury_copay_share", 0.5)), 0.0, 1.0)
	var floor_frac: float = clampf(float(scfg.get("treasury_solvency_floor", 0.25)), 0.0, 0.95)
	var next_s: int = int(srec.get("sovereign_copay_next_season", -1))
	base_out["next_eligible_season"] = next_s
	if next_s > now_abs:
		base_out["reason"] = "copay_on_cooldown"
		return base_out
	var tr: float = maxf(0.0, float(srec.get("treasury", 0.0)))
	var ref_tr: float = maxf(tr, float(srec.get("treasury_baseline", tr)))
	var floor_amt: float = ref_tr * floor_frac
	base_out["treasury"] = tr
	base_out["solvency_floor"] = floor_amt
	if tr <= floor_amt + 1e-6:
		base_out["reason"] = "treasury_below_solvency_floor"
		return base_out
	var avail: float = maxf(0.0, tr - floor_amt)
	var copay_lt: int = int(floorf(minf(float(cost) * share, avail)))
	if copay_lt <= 0:
		base_out["reason"] = "no_copay_available"
		return base_out
	base_out["eligible"] = true
	base_out["reason"] = ""
	base_out["copay_lt"] = copay_lt
	base_out["player_lt"] = maxi(0, cost - copay_lt)
	return base_out


## Unified pure affordability check for `tong_chu` Conserved Treasury Co-Pay (`F-P1-2`).
## Computes `{ok, eligible, player_share, treasury_share, total_cost, reason}` from
## [method sovereign_treasury_copay_quote] without mutating [param db].
static func can_afford_with_copay(
	db: WorldDB,
	sect_id: String,
	player: Character,
	stone_cost: int,
	gd: GameData = null,
	now_abs: int = 0
) -> Dictionary:
	var cost: int = maxi(0, stone_cost)
	var have: int = player.linh_thach if player != null else 0
	if cost <= 0:
		return {
			"ok": true,
			"eligible": false,
			"player_share": 0,
			"treasury_share": 0,
			"total_cost": 0,
			"reason": "",
		}
	if db == null or player == null or sect_id == "" or player.sect_id != sect_id:
		return {
			"ok": have >= cost,
			"eligible": false,
			"player_share": cost,
			"treasury_share": 0,
			"total_cost": cost,
			"reason": "" if have >= cost else "insufficient_stones",
		}
	var q: Dictionary = sovereign_treasury_copay_quote(gd, db, player, cost, now_abs)
	if not bool(q.get("eligible", false)):
		return {
			"ok": have >= cost,
			"eligible": false,
			"player_share": cost,
			"treasury_share": 0,
			"total_cost": cost,
			"reason": "" if have >= cost else str(q.get("reason", "insufficient_stones")),
			"copay_reason": str(q.get("reason", "not_eligible")),
		}
	var player_share: int = int(q.get("player_lt", cost))
	var treasury_share: int = int(q.get("copay_lt", 0))
	var can_pay: bool = have >= player_share
	return {
		"ok": can_pay,
		"eligible": true,
		"player_share": player_share,
		"treasury_share": treasury_share,
		"total_cost": cost,
		"reason": "" if can_pay else "insufficient_stones",
		"copay_reason": "",
	}


## Executes a strictly `MoneyLedger`-conserved `tong_chu` Treasury Co-Pay (`<= 1/year`, `>= 25%` solvency floor,
## zero Spirit Stone minting). Transfers `copay_lt` from `sect:<sid>` and `player_lt` from `player` to [param dest_account]
## (or an external market pool / sink burn when [param dest_account] points at the player's own sect treasury, preventing
## any self-payment exploit while preserving `|gap| == 0`).
static func execute_sovereign_treasury_copay(
	gd: GameData,
	db: WorldDB,
	player: Character,
	dest_account: String,
	total_stone_cost: int,
	reason: String,
	now_abs: int
) -> Dictionary:
	var quote: Dictionary = sovereign_treasury_copay_quote(gd, db, player, total_stone_cost, now_abs)
	if not bool(quote.get("eligible", false)):
		return {
			"ok": false,
			"reason": str(quote.get("reason", "not_eligible")),
			"quote": quote,
			"lines": ["Treasury co-pay unavailable (%s)." % str(quote.get("reason", "not_eligible"))],
		}
	var copay_lt: int = int(quote.copay_lt)
	var player_lt: int = int(quote.player_lt)
	if player.linh_thach < player_lt:
		return {
			"ok": false,
			"reason": "insufficient_stones",
			"quote": quote,
			"lines": ["Need %d personal Spirit Stones alongside %d treasury co-pay." % [player_lt, copay_lt]],
		}
	var srec: Dictionary = db.get_record("sects", player.sect_id)
	if not srec.has("treasury_baseline"):
		srec["treasury_baseline"] = maxf(0.0, float(srec.get("treasury", 0.0)))
	var ledger := MoneyLedger.new(db, player)
	var moved_sect: int = 0
	var moved_player: int = 0
	var sect_acct: String = "sect:%s" % player.sect_id
	var eff_dest: String = dest_account
	if eff_dest == sect_acct:
		var ms: String = str(srec.id) if str(srec.get("kind", "")) == "great" else str(srec.get("lord_id", ""))
		if ms == "":
			var srid: String = str(srec.get("region_id", ""))
			if srid != "":
				ms = str(db.peek_record("regions", srid).get("holder", ""))
		if ms != "" and db.has_record(MoneyLedger.TABLE, "pool:%s" % ms):
			eff_dest = "pool:%s" % ms
		elif db.has_record(MoneyLedger.TABLE, "pool:%s" % player.sect_id):
			eff_dest = "pool:%s" % player.sect_id
		else:
			eff_dest = ""
	if copay_lt > 0:
		if eff_dest != "" and eff_dest != sect_acct:
			moved_sect = int(ledger.transfer(sect_acct, eff_dest, float(copay_lt), "%s_copay" % reason))
		else:
			moved_sect = int(ledger.burn(sect_acct, float(copay_lt), "%s_copay" % reason))
	if player_lt > 0:
		if eff_dest != "":
			moved_player = int(ledger.transfer(MoneyLedger.PLAYER, eff_dest, float(player_lt), reason))
		else:
			moved_player = int(ledger.burn(MoneyLedger.PLAYER, float(player_lt), reason))
	var scfg: Dictionary = _sovereign_cfg(gd)
	var cd: int = maxi(4, int(scfg.get("treasury_copay_cooldown_seasons", 4)))
	srec = db.get_record("sects", player.sect_id)
	srec["sovereign_copay_last_season"] = now_abs
	srec["sovereign_copay_next_season"] = now_abs + cd
	db.put("sects", srec)
	return {
		"ok": true,
		"sect_id": player.sect_id,
		"copay_lt": moved_sect,
		"player_lt": moved_player,
		"total_paid": moved_sect + moved_player,
		"treasury_after": float(srec.get("treasury", 0.0)),
		"solvency_floor": float(quote.solvency_floor),
		"next_eligible_season": now_abs + cd,
		"lines": [
			"Paid %d Spirit Stones (%d from sect treasury co-pay, %d personal)." % [
				moved_sect + moved_player, moved_sect, moved_player
			]
		],
	}


static func _required_player_stones(
	gd: GameData, db: WorldDB, player: Character, total_cost: int, abs_season: int, use_treasury_copay: bool
) -> int:
	var cost: int = maxi(0, total_cost)
	if cost <= 0 or not use_treasury_copay or player == null:
		return cost
	var cp: Dictionary = can_afford_with_copay(db, player.sect_id, player, cost, gd, abs_season)
	if bool(cp.get("eligible", false)):
		return int(cp.get("player_share", cost))
	return cost


## Pays [param total_cost] Spirit Stones to [param dest_account] for a validated diplomacy or lever action.
## When [param use_treasury_copay] is true and the player is an eligible `tong_chu`, splits the ACTUAL
## destination payment 50/50 via [method execute_sovereign_treasury_copay] (`MoneyLedger.transfer()`, zero minting).
## Falls back cleanly to full personal payment when co-pay is disabled or ineligible.
static func apply_optional_treasury_copay(
	gd: GameData,
	db: WorldDB,
	player: Character,
	sect_id: String,
	action_kind: String,
	total_cost: int,
	dest_account: String,
	abs_season: int,
	use_treasury_copay: bool = true
) -> Dictionary:
	var cost: int = maxi(0, total_cost)
	if cost <= 0:
		return {"ok": true, "copay_used": false, "copay_lt": 0, "player_lt": 0, "total_paid": 0}
	if use_treasury_copay and player != null and player.sect_id == sect_id:
		var q: Dictionary = sovereign_treasury_copay_quote(gd, db, player, cost, abs_season)
		if bool(q.get("eligible", false)):
			var cp: Dictionary = execute_sovereign_treasury_copay(
				gd, db, player, dest_account, cost, action_kind, abs_season
			)
			if bool(cp.get("ok", false)):
				cp["copay_used"] = true
				return cp
			return cp
	if player == null or player.linh_thach < cost:
		var have_lt: int = player.linh_thach if player != null else 0
		return {
			"ok": false,
			"reason": "insufficient_stones",
			"lines": ["Need %d Spirit Stones (have %d)." % [cost, have_lt]],
		}
	var paid: int = int(MoneyLedger.player_pay(db, player, dest_account, float(cost), action_kind))
	return {
		"ok": true,
		"copay_used": false,
		"copay_lt": 0,
		"player_lt": paid,
		"total_paid": paid,
	}


## Pre-flight strength check for Thiên Xu Petition UI (Council D5b): exposes `sk / so < 1.15` outmatched warning flag
## so players see clearly whether Thiên Xu is strong enough to intervene militarily or only shift attitude.
static func thien_xu_petition_readiness(gd: GameData, db: WorldDB, target_sect_id: String) -> Dictionary:
	var ck_cfg: Dictionary = _ck_cfg(gd)
	var intervene_odds: float = float(ck_cfg.get("compact_intervene_odds", 1.15))
	var out := {
		"ok": false,
		"keeper_sect_id": "",
		"target_sect_id": target_sect_id,
		"keeper_strength": 0.0,
		"target_pact_strength": 0.0,
		"strength_ratio": 0.0,
		"intervene_odds": intervene_odds,
		"outmatched": true,
		"keeper_strained": false,
		"ready_to_intervene": false,
		"warning_flag": true,
		"warning_reason": "no_compact_keeper",
	}
	if gd == null or db == null or target_sect_id == "":
		return out
	var keeper: Dictionary = _find_compact_keeper_sect(db)
	var trec: Dictionary = db.peek_record("sects", target_sect_id)
	if keeper.is_empty() or trec.is_empty():
		return out
	var kid: String = str(keeper.get("id", ""))
	var greats: Array = _greats(db)
	var strength: Dictionary = strengths(gd, db, greats)
	var sk: float = float(strength.get(kid, 0.0))
	var so: float = _pact_strength(trec, kid, greats, strength)
	var ratio: float = sk / maxf(so, 1e-9)
	var outmatched: bool = ratio < intervene_odds
	var strained: bool = str(keeper.get("state", "steady")) in ["strained", "collapsing"]
	var at_war: bool = keeper.get("wars") is Array and not (keeper.wars as Array).is_empty()
	var warn_reason: String = ""
	if outmatched:
		warn_reason = "keeper_outmatched"
	elif strained:
		warn_reason = "keeper_strained"
	elif at_war:
		warn_reason = "keeper_at_war"
	out["ok"] = true
	out["keeper_sect_id"] = kid
	out["keeper_strength"] = sk
	out["target_pact_strength"] = so
	out["strength_ratio"] = snappedf(ratio, 0.001)
	out["outmatched"] = outmatched
	out["keeper_strained"] = strained
	out["ready_to_intervene"] = (not outmatched) and (not strained) and (not at_war)
	out["warning_flag"] = outmatched or strained or at_war
	out["warning_reason"] = warn_reason
	return out
