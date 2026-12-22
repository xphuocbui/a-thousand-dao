class_name SectPoliticsFast
extends RefCounted

## Pure-GDScript S3_sects hot-path accelerators and WeakRef-keyed read-only caches for [SectPolitics].
## Preserves 100% bit-exact RNG draw order/count, IEEE-754 arithmetic, tie-breaks, and event order.
## Zero `db._*` private accesses, zero `Packed*Array` COW write-back bugs, zero `bool(String)` casts.

const DIAL_KEYS: PackedStringArray = ["tax", "expansion", "openness", "war_readiness", "recruitment"]
const FOUND_PLACE_KINDS: Dictionary = {
	"village": true,
	"town": true,
	"peak": true,
	"gorge": true,
	"forest": true,
	"lake": true,
	"island": true,
}
const _REL_CODE: Dictionary = {"peace": 0, "pact": 1, "feud": 2, "war": 3, "truce": 4}
const _MAX_GD_CACHE := 8
const _MAX_TUNING_SEEDS := 8
const _MAX_TUNING_ENTRIES := 512
const _DEF_OM_MIN_YEAR := 1215
const _DEF_OM_SCHISM_CD := 45
const _DEF_OM_GLOB_SHAT_CD := 20
const _DEF_OM_GLOB_SCH_CD := 24
const _DEF_OM_MIN_GREATS := 5

# WeakRef-keyed per-GameData immutable config bundles (cached permanently only when `gd.is_frozen()`).
static var _cfg_cache: Dictionary = {}
# WeakRef-keyed per-GameData organic_macro_tuning cache (populated only when `gd.is_frozen()`).
static var _om_tuning_cache: Dictionary = {}
# Pure seed-keyed caches (independent of GameData / WorldDB).
static var _schism_bias_cache: Dictionary = {}
static var _schism_turb_cache: Dictionary = {}
static var _schism_bias_count: int = 0

# Single-owner native attitude packing scratch buffers (refcount stays 1 outside native call).
static var _att_mat_buf := PackedFloat64Array()
static var _rel_mat_buf := PackedByteArray()
static var _grudge_mat_buf := PackedFloat64Array()
static var _truce_mat_buf := PackedInt32Array()
static var _empty_f64 := PackedFloat64Array()
static var _empty_i32 := PackedInt32Array()


static func _prune_weak_cache(cache: Dictionary, cap: int) -> void:
	if cache.size() < cap:
		return
	var stale: Array = []
	for k in cache:
		var ev: Variant = cache[k]
		if not (ev is Dictionary):
			stale.append(k)
			continue
		var wr_v: Variant = (ev as Dictionary).get("gd_ref", null)
		if not (wr_v is WeakRef) or (wr_v as WeakRef).get_ref() == null:
			stale.append(k)
	for k in stale:
		cache.erase(k)
	if cache.size() >= cap:
		cache.clear()


static func _build_cfg_bundle(gd: GameData) -> Dictionary:
	var sm: Dictionary = gd.file("sects_members") if gd != null else {}
	var pol_v: Variant = sm.get("politics", null)
	var pol: Dictionary = pol_v as Dictionary if pol_v is Dictionary else {}
	var ck_v: Variant = pol.get("compact_keeper", null)
	var ck_cfg: Dictionary = ck_v as Dictionary if ck_v is Dictionary else {}
	var om_v: Variant = pol.get("organic_macro", null)
	var om_cfg: Dictionary = om_v as Dictionary if om_v is Dictionary else {}
	var em_top_v: Variant = sm.get("emergent", null)
	var em_pol_v: Variant = pol.get("emergent", null)
	var em_cfg: Dictionary = (
		em_top_v as Dictionary
		if em_top_v is Dictionary
		else (em_pol_v as Dictionary if em_pol_v is Dictionary else {})
	)
	var pr_arr: Array = pol.get("p_r", []) as Array if pol.get("p_r") is Array else []
	var p_r := PackedFloat64Array()
	p_r.resize(pr_arr.size())
	for i in pr_arr.size():
		p_r[i] = float(pr_arr[i])
	var has_econ: bool = gd != null and (gd.registry == null or gd.registry.has_file(WorldEconomy.FILE))
	var econ_file: Dictionary = gd.file(WorldEconomy.FILE) if has_econ else {}
	var money_v: Variant = econ_file.get("money", null)
	var rm: float = float((money_v as Dictionary).get("reserve_mult", 1.0)) if money_v is Dictionary else 1.0
	var has_mp: bool = gd != null and (gd.registry == null or gd.registry.has_file(MapProduction.DATA_FILE))
	var mp_file: Dictionary = gd.file(MapProduction.DATA_FILE) if has_mp else {}
	var uv_v: Variant = mp_file.get("unit_value", null)
	var unit_value: Dictionary = uv_v as Dictionary if uv_v is Dictionary else {}
	var has_wn: bool = gd != null and (gd.registry == null or gd.registry.has_file("world_names"))
	var world_names: Dictionary = gd.file("world_names") if has_wn else {}
	var has_wg: bool = gd != null and (gd.registry == null or gd.registry.has_file("world_generation"))
	var rank_last: String = "tong_chu"
	if has_wg:
		var sects_wg: Dictionary = gd.world_gen().sects
		var rl_v: Variant = sects_wg.get("rank_ladder", null)
		if rl_v is Array and not (rl_v as Array).is_empty():
			rank_last = str((rl_v as Array)[-1])
	var fl_v: Variant = pol.get("found_levels", null)
	var dd_v: Variant = sm.get("default_dials", null)
	var lf_v: Variant = pol.get("loy_f", null)
	var has_traits: bool = gd != null and gd.registry != null and gd.registry.has_file(NpcTraits.FILE)
	return {
		"gd_ref": weakref(gd) if gd != null else null,
		"pol": pol,
		"ck_cfg": ck_cfg,
		"om_cfg": om_cfg,
		"em_cfg": em_cfg,
		"p_r": p_r,
		"reserve_mult": rm,
		"unit_value": unit_value,
		"world_names": world_names,
		"rank_ladder_last": rank_last,
		"found_levels": fl_v as Dictionary if fl_v is Dictionary else {},
		"default_dials": dd_v as Dictionary if dd_v is Dictionary else {},
		"loy_f": lf_v as Dictionary if lf_v is Dictionary else {},
		"has_traits_file": has_traits,
		"collapse_seasons": int(pol.get("collapse_seasons", 4)),
		"bold_abs_sum": float(pol.get("bold_abs_sum", 3)),
		"bold_extra_step": int(pol.get("bold_extra_step", 1)),
		"ck_exp_max": clampi(int(ck_cfg.get("expansion_max", 1)), 0, 4),
		"ck_hostile_mult": maxf(0.0, float(ck_cfg.get("peacekeeper_hostile_mult", 1.0))),
		"m_k": float(pol.get("m", 0.0)),
		"lv_k": float(pol.get("lv", 0.0)),
		"align_same": float(pol.get("align_same", 0.0)),
		"align_opposed": float(pol.get("align_opposed", 0.0)),
		"p_k": float(pol.get("p_k", 0.0)),
		"b_k": float(pol.get("b_k", 0.0)),
		"k_a": float(pol.get("k_a", 0.0)),
		"pact_line": float(pol.get("pact_line", 0.0)),
		"pact_hysteresis": float(pol.get("pact_hysteresis", 0.0)),
		"feud_line": float(pol.get("feud_line", 0.0)),
		"feud_end": float(pol.get("feud_end", 0.0)),
		"grudge_fade": float(pol.get("grudge_fade", 0.0)),
		"found_chance": float(pol.get("found_chance", 0.0)),
		"found_realm_min": int(pol.get("found_realm_min", 0)),
		"found_treasury": float(pol.get("found_treasury", 0.0)),
		"k_tax": float(pol.get("k_tax", 0.0)),
		"k_prot": float(pol.get("k_prot", 0.0)),
		"k_rest": float(pol.get("k_rest", 0.0)),
		"k_refuse": float(pol.get("k_refuse", 0.0)),
		"seek_attitude": float(pol.get("seek_attitude", 20.0)),
		"new_lord_loyalty": float(pol.get("new_lord_loyalty", 50.0)),
		"seek_lord_attitude": float(pol.get("seek_lord_attitude", 0.0)),
	}


## Returns a read-only config bundle for [param gd], cached permanently via WeakRef when `gd.is_frozen()`.
## Unfrozen test fixtures are built fresh to prevent stale reads on in-place dictionary mutations.
static func cfg_bundle(gd: GameData) -> Dictionary:
	if gd == null:
		return _build_cfg_bundle(null)
	if not gd.is_frozen():
		return _build_cfg_bundle(gd)
	var gid: int = gd.get_instance_id()
	var hit: Variant = _cfg_cache.get(gid, null)
	if hit is Dictionary:
		var entry: Dictionary = hit as Dictionary
		var wr_v: Variant = entry.get("gd_ref", null)
		if wr_v is WeakRef and is_same((wr_v as WeakRef).get_ref(), gd):
			return entry
	_prune_weak_cache(_cfg_cache, _MAX_GD_CACHE)
	var built: Dictionary = _build_cfg_bundle(gd)
	_cfg_cache[gid] = built
	return built


# --- Pure Seed & Organic Macro Tuning Caches ----------------------------------


static func _jitter_float(base_val: float, jitter_pct: float, key: String) -> float:
	if jitter_pct <= 0.0:
		return base_val
	var h: int = int(RngUtils.stable_hash(key) % 1001)
	var u: float = (float(h) / 500.0) - 1.0  # [-1.0, +1.0]
	return base_val * (1.0 + u * jitter_pct)


static func _jitter_int_cd(base_val: int, jitter_pct: float, key: String) -> int:
	return maxi(1, int(roundf(_jitter_float(float(base_val), jitter_pct, key))))


## Cached deterministic per-seed sect-instability weighting (`0.65x..1.55x`).
static func schism_seed_bias_cached(game_seed: String, sid: String) -> float:
	var by_sid_v: Variant = _schism_bias_cache.get(game_seed, null)
	if by_sid_v is Dictionary:
		var bv: Variant = (by_sid_v as Dictionary).get(sid, null)
		if bv != null:
			return float(bv)
	var h: int = int(RngUtils.stable_hash("%s:%s:schism_seed_bias" % [game_seed, sid]) % 10001)
	var val: float = 0.65 + (float(h) / 10000.0) * 0.90
	if _schism_bias_count >= _MAX_TUNING_ENTRIES:
		_schism_bias_cache.clear()
		_schism_bias_count = 0
	var by_sid: Dictionary = by_sid_v as Dictionary if by_sid_v is Dictionary else {}
	if not (by_sid_v is Dictionary):
		_schism_bias_cache[game_seed] = by_sid
	by_sid[sid] = val
	_schism_bias_count += 1
	return val


## Cached per-year `schism_turb` hit check (1 slot per `(game_seed, sid)` — zero growth over centuries).
static func schism_turb_hit_cached(game_seed: String, sid: String, year: int) -> bool:
	var by_sid_v: Variant = _schism_turb_cache.get(game_seed, null)
	var by_sid: Dictionary
	if by_sid_v is Dictionary:
		by_sid = by_sid_v as Dictionary
		var prev_v: Variant = by_sid.get(sid, null)
		if prev_v is Array and int((prev_v as Array)[0]) == year:
			return bool((prev_v as Array)[1])
	else:
		if _schism_turb_cache.size() >= _MAX_TUNING_SEEDS:
			_schism_turb_cache.clear()
		by_sid = {}
		_schism_turb_cache[game_seed] = by_sid
	var hit: bool = int(RngUtils.stable_hash("schism_turb:%s:%s:%d" % [game_seed, sid, year]) % 100) < 22
	by_sid[sid] = [year, hit]
	return hit


static func _compute_organic_macro_tuning(
	om: Dictionary,
	game_seed: String,
	sid: String,
	last_event_year: int,
	st_war: float,
	st_crisis: float,
	min_year_def: int,
	sect_cd_def: int,
	glob_shat_cd_def: int,
	glob_sch_cd_def: int,
	min_greats_def: int
) -> Dictionary:
	var min_year: int = int(om.get("min_year", min_year_def))
	var init_delay_max: int = maxi(0, int(om.get("initial_schism_delay_max_years", 20)))
	var base_sect_schism_cd: int = maxi(1, int(om.get("schism_cooldown_years", sect_cd_def)))
	var base_global_shatter_cd: int = maxi(1, int(om.get("global_shatter_cooldown_years", glob_shat_cd_def)))
	var base_global_schism_cd: int = maxi(1, int(om.get("global_schism_cooldown_years", glob_sch_cd_def)))
	var base_overext_sect_cd: int = maxi(1, int(om.get("overextended_schism_cooldown_years", 24)))
	var base_overext_global_cd: int = maxi(1, int(om.get("overextended_global_schism_cooldown_years", 14)))
	var jitter_pct: float = clampf(float(om.get("cooldown_jitter_pct", 0.30)), 0.0, 0.50)
	var base_min_greats: int = maxi(2, int(om.get("shatter_min_greats", min_greats_def)))
	var grace_seasons: int = maxi(0, int(om.get("promotion_shatter_grace_seasons", 40)))
	var shatter_min_members: int = maxi(1, int(om.get("shatter_min_members", 50)))
	var base_shatter_small: float = float(om.get("shatter_threshold_small", 90.0))
	var base_shatter_large: float = float(om.get("shatter_threshold_large", 120.0))
	var base_schism_thr: float = float(om.get("schism_threshold", 100.0))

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
		var calm_h: int = int(RngUtils.stable_hash("calm_schism_seed:%s" % game_seed) % 1001)
		var calm_scale: float = 0.78 + (float(calm_h) / 1000.0) * 0.80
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


## Returns a read-only cached `organic_macro_tuning` dictionary when `gd.is_frozen()` is true
## (eliminating ~12 UTF-8 FNV-1a loops and 4 `pow()` calls per lookup).
static func organic_macro_tuning_cached(
	gd: GameData,
	db: WorldDB,
	game_seed: String,
	sid: String,
	last_event_year: int,
	st_war_opt: float = NAN,
	st_crisis_opt: float = NAN
) -> Dictionary:
	var st_war: float = StorytellerRules.mult(db, "war_mult", gd) if is_nan(st_war_opt) else st_war_opt
	var st_crisis: float = StorytellerRules.mult(db, "crisis_freq_mult", gd) if is_nan(st_crisis_opt) else st_crisis_opt
	if gd == null or not gd.is_frozen():
		var om_u: Dictionary = cfg_bundle(gd).om_cfg as Dictionary
		return _compute_organic_macro_tuning(
			om_u, game_seed, sid, last_event_year, st_war, st_crisis,
			_DEF_OM_MIN_YEAR,
			_DEF_OM_SCHISM_CD,
			_DEF_OM_GLOB_SHAT_CD,
			_DEF_OM_GLOB_SCH_CD,
			_DEF_OM_MIN_GREATS
		)
	var gid: int = gd.get_instance_id()
	var g_entry: Dictionary
	var g_hit: Variant = _om_tuning_cache.get(gid, null)
	if g_hit is Dictionary:
		var gd_e: Dictionary = g_hit as Dictionary
		var wr_v: Variant = gd_e.get("gd_ref", null)
		if wr_v is WeakRef and is_same((wr_v as WeakRef).get_ref(), gd):
			g_entry = gd_e
		else:
			g_entry = {}
	else:
		g_entry = {}
	if g_entry.is_empty():
		_prune_weak_cache(_om_tuning_cache, _MAX_GD_CACHE)
		g_entry = {"gd_ref": weakref(gd), "by_seed": {}, "count": 0}
		_om_tuning_cache[gid] = g_entry
	var by_seed: Dictionary = g_entry.by_seed as Dictionary
	var seed_d_v: Variant = by_seed.get(game_seed, null)
	var seed_d: Dictionary
	if seed_d_v is Dictionary:
		seed_d = seed_d_v as Dictionary
	else:
		if by_seed.size() >= _MAX_TUNING_SEEDS:
			by_seed.clear()
			g_entry["count"] = 0
		seed_d = {}
		by_seed[game_seed] = seed_d
	var sid_d_v: Variant = seed_d.get(sid, null)
	if sid_d_v is Dictionary:
		var prev_v: Variant = (sid_d_v as Dictionary).get(last_event_year, null)
		if prev_v is Array:
			var pa: Array = prev_v as Array
			if float(pa[0]) == st_war and float(pa[1]) == st_crisis:
				return pa[2] as Dictionary
	var om: Dictionary = cfg_bundle(gd).om_cfg as Dictionary
	var res: Dictionary = _compute_organic_macro_tuning(
		om, game_seed, sid, last_event_year, st_war, st_crisis,
		_DEF_OM_MIN_YEAR,
		_DEF_OM_SCHISM_CD,
		_DEF_OM_GLOB_SHAT_CD,
		_DEF_OM_GLOB_SCH_CD,
		_DEF_OM_MIN_GREATS
	)
	if int(g_entry.count) >= _MAX_TUNING_ENTRIES:
		by_seed.clear()
		seed_d = {}
		by_seed[game_seed] = seed_d
		g_entry["count"] = 0
	var sid_d: Dictionary = sid_d_v as Dictionary if sid_d_v is Dictionary else {}
	if not (sid_d_v is Dictionary):
		seed_d[sid] = sid_d
	if not sid_d.has(last_event_year):
		g_entry["count"] = int(g_entry.count) + 1
	sid_d[last_event_year] = [st_war, st_crisis, res]
	return res


# --- Zero-alloc Table Helpers -------------------------------------------------


## Collects active sects directly from `db.table_view("sects")` sorted by `id` ascending.
static func collect_active_sects(db: WorldDB) -> Array:
	var out: Array = []
	for s_v in db.table_view("sects").values():
		if s_v is Dictionary and str((s_v as Dictionary).get("status", "")) == "active":
			out.append(s_v)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	return out


## Filters `active` down to `kind == "great"` preserving sort order without lambda overhead.
static func filter_greats(active: Array) -> Array:
	var out: Array = []
	for s_v in active:
		if str((s_v as Dictionary).get("kind", "")) == "great":
			out.append(s_v)
	return out


## Computes leader trait signature via `db.table_view("people")` (no `sync_age_slot` flush).
static func head_trait_sig(db: WorldDB, lid: String) -> String:
	if lid == "":
		return ""
	var head_v: Variant = db.table_view("people").get(lid, null)
	if not (head_v is Dictionary):
		return "dead"
	var head: Dictionary = head_v as Dictionary
	if not bool(head.get("alive", false)):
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


## Gathers realm-bucketed sorted war-eligible members via `db.table_view` (no per-member `sync_age_slot`).
static func sorted_war_members(db: WorldDB, sid: String) -> Array:
	var srec_v: Variant = db.table_view("sects").get(sid, null)
	var srec: Dictionary = srec_v as Dictionary if srec_v is Dictionary else {}
	var mem_ids_v: Variant = srec.get("members", null)
	var mem_ids: Array = mem_ids_v as Array if mem_ids_v is Array else []
	var buckets: Array = [[], [], [], [], []]
	var rec_by_id := {}
	if not mem_ids.is_empty():
		var people_tbl: Dictionary = db.table_view("people")
		var live_ids: Array = []
		var pruned: bool = false
		for pid in mem_ids:
			var spid: String = str(pid)
			var pv: Variant = people_tbl.get(spid, null)
			if not (pv is Dictionary):
				pruned = true
				continue
			var p: Dictionary = pv as Dictionary
			if not bool(p.get("alive", false)) or str(p.get("sect_id", "")) != sid:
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
	var out: Array = []
	for rl in 5:
		var b: Array = buckets[rl]
		if b.size() > 1:
			b.sort()
		for spid in b:
			out.append(rec_by_id[spid])
	return out


## Native attitude-matrix packer using single-owner scratch buffers and fast `"peace"` bypass.
static func pack_attitudes_mats(
	sects: Array, ids: PackedStringArray, s_atts: Array, s_rels: Array, n: int
) -> Dictionary:
	var nn: int = n * n
	if _att_mat_buf.size() != nn:
		_att_mat_buf.resize(nn)
	if _rel_mat_buf.size() != nn:
		_rel_mat_buf.resize(nn)
	var has_any_grudge: bool = false
	var has_any_truce: bool = false
	var rel_codes: Dictionary = _REL_CODE
	for i in n:
		var s: Dictionary = sects[i] as Dictionary
		var gv: Variant = s.get("grudge", null)
		if gv is Dictionary and not (gv as Dictionary).is_empty():
			has_any_grudge = true
		var tv: Variant = s.get("truce", null)
		if tv is Dictionary and not (tv as Dictionary).is_empty():
			has_any_truce = true
		var s_att: Dictionary = s_atts[i] as Dictionary
		var s_rel: Dictionary = s_rels[i] as Dictionary
		var row_off: int = i * n
		var att_empty: bool = s_att.is_empty()
		var rel_empty: bool = s_rel.is_empty()
		if att_empty and rel_empty:
			for j in n:
				if j != i:
					var sl0: int = row_off + j
					_att_mat_buf[sl0] = 0.0
					_rel_mat_buf[sl0] = 0
		elif att_empty:
			for j in n:
				if j == i:
					continue
				var sl1: int = row_off + j
				_att_mat_buf[sl1] = 0.0
				var rv1: Variant = s_rel.get(ids[j], null)
				_rel_mat_buf[sl1] = 0 if (rv1 == null or rv1 == "peace") else int(rel_codes.get(rv1, 0))
		elif rel_empty:
			for j in n:
				if j == i:
					continue
				var sl2: int = row_off + j
				var av2: Variant = s_att.get(ids[j], null)
				_att_mat_buf[sl2] = float(av2) if av2 != null else 0.0
				_rel_mat_buf[sl2] = 0
		else:
			for j in n:
				if j == i:
					continue
				var oid: String = ids[j]
				var sl3: int = row_off + j
				var av3: Variant = s_att.get(oid, null)
				_att_mat_buf[sl3] = float(av3) if av3 != null else 0.0
				var rv3: Variant = s_rel.get(oid, null)
				_rel_mat_buf[sl3] = 0 if (rv3 == null or rv3 == "peace") else int(rel_codes.get(rv3, 0))
	var grudge_arg: PackedFloat64Array = _empty_f64
	var truce_arg: PackedInt32Array = _empty_i32
	if has_any_grudge or has_any_truce:
		var id_to_idx := {}
		for i in n:
			id_to_idx[ids[i]] = i
		if has_any_grudge:
			if _grudge_mat_buf.size() != nn:
				_grudge_mat_buf.resize(nn)
			_grudge_mat_buf.fill(0.0)
			for i in n:
				var sg_v: Variant = (sects[i] as Dictionary).get("grudge", null)
				if sg_v is Dictionary and not (sg_v as Dictionary).is_empty():
					var row_g: int = i * n
					var sg: Dictionary = sg_v as Dictionary
					for oid in sg:
						var gi_v: Variant = id_to_idx.get(oid, null)
						if gi_v != null:
							_grudge_mat_buf[row_g + int(gi_v)] = float(sg[oid])
			grudge_arg = _grudge_mat_buf
		if has_any_truce:
			if _truce_mat_buf.size() != nn:
				_truce_mat_buf.resize(nn)
			_truce_mat_buf.fill(0)
			for i in n:
				var st_v: Variant = (sects[i] as Dictionary).get("truce", null)
				if st_v is Dictionary and not (st_v as Dictionary).is_empty():
					var row_t: int = i * n
					var st_d: Dictionary = st_v as Dictionary
					for oid in st_d:
						var ti_v: Variant = id_to_idx.get(oid, null)
						if ti_v != null:
							_truce_mat_buf[row_t + int(ti_v)] = int(st_d[oid])
			truce_arg = _truce_mat_buf
	return {
		"att_mat": _att_mat_buf,
		"rel_mat": _rel_mat_buf,
		"grudge_arg": grudge_arg,
		"truce_arg": truce_arg,
		"has_any_grudge": has_any_grudge,
	}


## Single-pass border-region query over `db.table_view("regions")`.
static func border_regions(db: WorldDB, adj: Dictionary, held_a: Dictionary, did: String) -> Array:
	var out: Array = []
	for r_v in db.table_view("regions").values():
		var r: Dictionary = r_v as Dictionary
		if str(r.get("holder", "")) != did:
			continue
		for nb in adj.get(int(r.continent_id), []):
			if held_a.has(int(nb)):
				out.append(str(r.id))
				break
	out.sort()
	return out


## Single-pass goal selector using `db.table_view` and O(1) border-region set lookups.
static func select_goal(
	gd: GameData,
	db: WorldDB,
	a: Dictionary,
	d: Dictionary,
	strength: Dictionary,
	prior_wars: int,
	adj: Dictionary,
	held_a: Dictionary
) -> Dictionary:
	var bnd: Dictionary = cfg_bundle(gd)
	var c: Dictionary = bnd.pol as Dictionary
	var exp_d: int = int(a.dials.get("expansion", 2))
	var did: String = str(d.id)
	var border: Array = border_regions(db, adj, held_a, did)
	var gt: Dictionary = c.goal_thresholds as Dictionary
	if (exp_d >= 3 or (prior_wars >= 1 and exp_d >= 2)) and not border.is_empty():
		var seat_rid: String = str(d.get("region_id", ""))
		for rid in border:
			if rid != seat_rid or float(strength.get(did, 0.0)) < 0.65 * float(d.get("s0", 0.0)):
				return {
					"kind": "region",
					"id": rid,
					"name": str(db.peek_record("regions", rid).name),
					"threshold": int(gt.region),
				}
	var border_set: Dictionary = {}
	for rid_b in border:
		border_set[rid_b] = true
	if exp_d >= 2 or prior_wars >= 1:
		for s_v in db.table_view("sects").values():
			var v: Dictionary = s_v as Dictionary
			if (
				str(v.get("lord_id", "")) == did
				and str(v.get("status", "")) == "active"
				and border_set.has(str(v.get("region_id", "")))
			):
				return {
					"kind": "vassal",
					"id": str(v.id),
					"name": str(v.name),
					"threshold": int(gt.vassal),
				}
	var best := {}
	var best_v: float = -1.0
	var unit: Dictionary = bnd.unit_value as Dictionary
	for p_v in db.table_view("places").values():
		var p: Dictionary = p_v as Dictionary
		if not border_set.has(str(p.get("region_id", ""))) or str(p.get("holder", "")) != did or not p.has("site"):
			continue
		var psite: Dictionary = p.site as Dictionary
		var val: float = float(psite.get("last_output", 0.0)) * float(unit.get(str(psite.get("resource", "")), 1))
		if val > best_v:
			best_v = val
			best = p
	return (
		{}
		if best.is_empty()
		else {"kind": "site", "id": str(best.id), "name": str(best.name), "threshold": int(gt.site)}
	)


## Single-pass megabattle ruin site picker over `db.table_view` (eliminates 4 repeated scans over candidate pools).
static func pick_megabattle_place_id(
	db: WorldDB, w: Dictionary, a: Dictionary, d: Dictionary, seed_s: String, target_rid: String
) -> String:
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
	var ruin_counts: Dictionary = {}
	var w_led_mb: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	if not w_led_mb.is_empty() and w_led_mb.get("ruins") is Array:
		for raw_ru in w_led_mb["ruins"] as Array:
			if raw_ru is Dictionary and bool((raw_ru as Dictionary).get("map_active", true)):
				var rpl_id: String = str((raw_ru as Dictionary).get("place_id", "")).strip_edges()
				if rpl_id != "":
					ruin_counts[rpl_id] = int(ruin_counts.get(rpl_id, 0)) + 1

	var war_salt: String = "%s:%s:%d" % [seed_s, str(w.get("id", "")), int(w.get("seasons", 0))]
	var a_id: String = str(a.get("id", ""))
	var d_id: String = str(d.get("id", ""))
	var g: Dictionary = w.get("goal", {}) if w.get("goal") is Dictionary else {}
	var gkind: String = str(g.get("kind", ""))
	var gid: String = str(g.get("id", ""))

	var r0: Array[String] = []
	var b0: Array[String] = []
	var r1: Array[String] = []
	var b1: Array[String] = []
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
		var rc: int = int(ruin_counts.get(pid, 0))
		if in_target_r:
			if not is_prot:
				region_cands.append(pid)
				if rc == 0:
					r0.append(pid)
				elif rc < 2:
					r1.append(pid)
			else:
				fallback.append(pid)
		elif not is_prot:
			var ph: String = str(pl.get("holder", ""))
			if ph == d_id or ph == a_id:
				border_cands.append(pid)
				if rc == 0:
					b0.append(pid)
				elif rc < 2:
					b1.append(pid)
	var pool: Array[String] = r0 if not r0.is_empty() else (b0 if not b0.is_empty() else (r1 if not r1.is_empty() else b1))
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


## Lazy single-pass vassal founding: skips all table scans when no great sect passes `found_chance`,
## and shares one pass over `regions`, `places`, `living_raw`, and `sects` when 1+ greats roll true.
static func found_sects(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	year: int,
	season_i: int,
	game_seed: String,
	active: Array,
	greats: Array,
	out_founders: Array
) -> Array:
	var bnd: Dictionary = cfg_bundle(gd)
	var found_chance: float = float(bnd.found_chance)
	var found_realm_min: int = int(bnd.found_realm_min)
	var found_treasury: float = float(bnd.found_treasury)
	var news: Array = []
	var vassal_counts := {}
	for s in active:
		if str(s.get("kind", "")) == "minor":
			var lid: String = str(s.get("lord_id", ""))
			if lid != "":
				vassal_counts[lid] = int(vassal_counts.get(lid, 0)) + 1
	var abs_s: int = MapChange.abs_season(year, season_i)
	var pending: Array = []
	var pending_gids := {}
	for g in greats:
		var gid: String = str(g.id)
		if int(vassal_counts.get(gid, 0)) >= int(g.get("minor_start", 0)):
			continue
		var r := RandomNumberGenerator.new()
		r.seed = RngUtils.stable_hash("%s:found:%s:%d" % [game_seed, gid, abs_s])
		if r.randf() >= found_chance:
			continue
		pending.append([g, r, gid])
		pending_gids[gid] = true
	if pending.is_empty():
		return news

	# Build shared per-season lookup tables once for all great sects that rolled true.
	var regs_by_gid := {}
	var needed_rids := {}
	for reg_v in db.table_view("regions").values():
		var reg: Dictionary = reg_v as Dictionary
		var rh: String = str(reg.get("holder", ""))
		if pending_gids.has(rh):
			var rid: String = str(reg.id)
			needed_rids[rid] = true
			var rset_v: Variant = regs_by_gid.get(rh, null)
			if rset_v is Dictionary:
				(rset_v as Dictionary)[rid] = true
			else:
				regs_by_gid[rh] = {rid: true}

	var place_region := {}
	var best_place_by_rid := {}  # rid -> [place_dict, dens, order_idx]
	var place_idx: int = 0
	var places_vals: Array = db.table_view("places").values()
	for p_v in places_vals:
		var p: Dictionary = p_v as Dictionary
		var prid: String = str(p.get("region_id", ""))
		place_region[str(p.id)] = prid
		if (
			needed_rids.has(prid)
			and not bool(p.get("hidden", false))
			and str(p.get("sect_id", "")) == ""
			and FOUND_PLACE_KINDS.has(str(p.get("kind", "")))
		):
			var dens: float = LandQi.effective_base_density(p, true)
			var cur_v: Variant = best_place_by_rid.get(prid, null)
			if cur_v == null or dens > float((cur_v as Array)[1]):
				best_place_by_rid[prid] = [p, dens, place_idx]
		place_idx += 1

	var best_founder_by_rid := {}
	var living_list: Array = []
	var scanned_living: bool = false
	var taken := {}
	var built_taken: bool = false
	var names: Dictionary = bnd.world_names as Dictionary
	var found_levels: Dictionary = bnd.found_levels as Dictionary
	var default_dials: Dictionary = bnd.default_dials as Dictionary
	var rank_last: String = str(bnd.rank_ladder_last)

	for item in pending:
		var g: Dictionary = item[0] as Dictionary
		var r: RandomNumberGenerator = item[1] as RandomNumberGenerator
		var gid: String = str(item[2])
		var regions_v: Variant = regs_by_gid.get(gid, null)
		if not (regions_v is Dictionary):
			continue
		var regions: Dictionary = regions_v as Dictionary
		var best_place := {}
		var best_d: float = -1.0
		var best_pidx: int = 2147483647
		for rid in regions:
			var bp_v: Variant = best_place_by_rid.get(rid, null)
			if bp_v is Array:
				var bp_arr: Array = bp_v as Array
				var bp_d: Dictionary = bp_arr[0] as Dictionary
				if str(bp_d.get("sect_id", "")) == "":
					var d_v: float = float(bp_arr[1])
					var p_i: int = int(bp_arr[2])
					if d_v > best_d or (d_v == best_d and p_i < best_pidx):
						best_d = d_v
						best_pidx = p_i
						best_place = bp_d
				else:
					# Rare overlapping-holder case: rescan this single region in exact original order.
					var rescan_idx: int = 0
					for p_v in places_vals:
						var pp: Dictionary = p_v as Dictionary
						if (
							str(pp.get("region_id", "")) == rid
							and not bool(pp.get("hidden", false))
							and str(pp.get("sect_id", "")) == ""
							and FOUND_PLACE_KINDS.has(str(pp.get("kind", "")))
						):
							var dens2: float = LandQi.effective_base_density(pp, true)
							if dens2 > best_d or (dens2 == best_d and rescan_idx < best_pidx):
								best_d = dens2
								best_pidx = rescan_idx
								best_place = pp
						rescan_idx += 1
		if best_place.is_empty():
			continue

		if not scanned_living:
			living_list = db.living_raw()
			for lp_v in living_list:
				var lp: Dictionary = lp_v as Dictionary
				if (
					not bool(lp.get("alive", false))
					or bool(lp.get("is_player", false))
					or bool(lp.get("is_beast", false))
					or str(lp.get("sect_id", "")) != ""
				):
					continue
				if int(lp.get("realm_index", 0)) < found_realm_min:
					continue
				var lrid: String = str(place_region.get(str(lp.get("location_id", "")), ""))
				if not needed_rids.has(lrid):
					continue
				var prev_f: Variant = best_founder_by_rid.get(lrid, null)
				if prev_f == null:
					best_founder_by_rid[lrid] = lp
				else:
					var pf: Dictionary = prev_f as Dictionary
					var rl_lp: int = int(lp.realm_index)
					var rl_pf: int = int(pf.realm_index)
					if rl_lp > rl_pf or (rl_lp == rl_pf and str(lp.id) < str(pf.id)):
						best_founder_by_rid[lrid] = lp
			scanned_living = true

		var founder := {}
		var need_founder_rescan: bool = false
		for rid in regions:
			var fc_v: Variant = best_founder_by_rid.get(rid, null)
			if fc_v == null:
				continue
			var fc: Dictionary = fc_v as Dictionary
			if str(fc.get("sect_id", "")) != "":
				need_founder_rescan = true
				break
			if (
				founder.is_empty()
				or int(fc.realm_index) > int(founder.realm_index)
				or (int(fc.realm_index) == int(founder.realm_index) and str(fc.id) < str(founder.id))
			):
				founder = fc
		if need_founder_rescan:
			founder = {}
			for lp_v in living_list:
				var lp: Dictionary = lp_v as Dictionary
				if (
					not bool(lp.get("alive", false))
					or bool(lp.get("is_player", false))
					or bool(lp.get("is_beast", false))
					or str(lp.get("sect_id", "")) != ""
				):
					continue
				if (
					int(lp.get("realm_index", 0)) < found_realm_min
					or not regions.has(str(place_region.get(str(lp.get("location_id", "")), "")))
				):
					continue
				if (
					founder.is_empty()
					or int(lp.realm_index) > int(founder.realm_index)
					or (int(lp.realm_index) == int(founder.realm_index) and str(lp.id) < str(founder.id))
				):
					founder = lp
		if founder.is_empty():
			continue

		if not built_taken:
			for s_v in db.table_view("sects").values():
				taken[str((s_v as Dictionary).name)] = true
			built_taken = true
		var nm: String = ""
		for _i in 20:
			nm = "%s %s" % [RngUtils.pick(r, names.sect_first), RngUtils.pick(r, names.sect_suffix)]
			if not taken.has(nm):
				break
		taken[nm] = true

		# Flush deferred age/aged_old on the single chosen founder before mutating/putting.
		var founder_id: String = str(founder.id)
		founder = db.peek_record("people", founder_id)

		var lv: Dictionary = found_levels.duplicate()
		var inv := {}
		var spend := {}
		for tr in SectEconomy.TRACKS:
			inv[tr] = SectEconomy.total_cost(gd, tr, float(lv.get(tr, 0)))
			spend[tr] = 0.0
		var rec := {
			"name": nm,
			"key": "founded_%d_%d_%s" % [year, season_i, gid],
			"kind": "minor",
			"alignment": str(g.get("alignment", "trung")),
			"specialty": "",
			"hq_place_id": str(best_place.id),
			"region_id": str(best_place.get("region_id", "")),
			"leader_id": founder_id,
			"members": [founder_id],
			"status": "active",
			"founded_year": year,
			"levels": lv,
			"invested": inv,
			"spend": spend,
			"treasury": 0.0,
			"lord_id": gid,
			"loyalty": 60.0,
			"loyalty_state": "loyal",
			"attitude": {},
			"grudge": {},
			"relation": {},
			"truce": {},
			"wars": [],
			"dials": default_dials.duplicate(),
		}
		var sid: String = db.add("sects", rec)
		WorldLedgers.record_succession(db, sid, {
			"sect_name": nm,
			"leader_id": founder_id,
			"leader_name": str(founder.get("name", founder_id)),
			"start_year": year,
			"start_season": season_i,
			"role": "founder",
			"reign_cause_ref": "sect_founded",
			"skip_close_prev": true,
		})
		money.transfer("npc:%s" % founder_id, "sect:%s" % sid, found_treasury, "sect_founding")
		founder["sect_id"] = sid
		founder["sect_rank"] = rank_last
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
			"ev_id": "tong_chu:%s:%d:%d" % [founder_id, year, season_i],
		})
		db.put("people", founder)
		out_founders.append(founder)
		best_place["sect_id"] = sid
		best_place["holder"] = sid
		ProvinceBuildings.invalidate_bills(db)
		var f_name: String = str(founder.get("name", founder_id))
		news.append(
			db.log_event(
				year,
				season_i,
				"sect_founded_new",
				"%s lập %s tại %s, quy phục %s." % [f_name, nm, best_place.name, g.name],
				[founder_id, sid, gid],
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
