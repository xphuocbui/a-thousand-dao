class_name NpcMilestones
extends RefCounted
## Lull-Breaker 2-Beat Personal Milestones inside `S8.3` (`Intent -> Outcome`, `3–6` seasons,
## zero `w_npc_arcs` slot contention; `design/gdd/npc-agency-and-arcs.md` #51 Rule 10, Formula M).
##
## Guarantees:
## - Runs strictly on living Tier-0 and Tier-1 non-beast, non-player cultivators.
## - NEVER reads `observer_watched` or `memorials` (100% Read-Only Observer parity).
## - ZERO `session.rng` draws (`ADR-0002`): deterministic keyed RNG via `RngUtils.stable_hash`.
## - Strict economy conservation (`|gap| < 1e-5`): all forging/clan-founding costs burn via
##   `MoneyLedger.burn("npc:" + pid, cost_lt, "milestone_forge")`, zero cash minted.
## - Hard caps: `<= 1` forged art/relic per NPC, `<= 1` founded branch clan per NPC,
##   `<= 128` global dynamic forged techniques (`w_world_ledgers["dynamic_techniques_count"]`),
##   and `<= +8%` (`0.08`) personal cultivation bonus ceiling.

const _NpcMemories := preload("res://src/gameplay/world/npc_memories.gd")
const _DaoLineages := preload("res://src/gameplay/world/dao_lineages.gd")
const _DynamicAges := preload("res://src/gameplay/world/dynamic_ages_engine.gd")
const _AgencyGuards := preload("res://src/gameplay/world/npc_agency_guards.gd")

## Quiet threshold before 2-beat lull-breakers begin ramping (`12` seasons = `3` years).
const LULL_START_SEASONS: int = 12
## Quiet ceiling reaching near-certainty (`28` seasons = `7` years).
const LULL_CEILING_SEASONS: int = 28
## Maximum trigger probability ceiling (`0.95`, GDD `#51` Formula M).
const PROB_CEILING: float = 0.95
## Inclusive `Intent -> Outcome` duration range in seasons (`3..6`).
const DUR_MIN: int = 3
const DUR_MAX: int = 6

## Hard caps & power ceilings (`#51` Rule 10 & Formula M defaults; overridden by `npc_agency.json`).
const MAX_FORGED_PER_NPC: int = 1
const MAX_FOUNDED_CLANS_PER_NPC: int = 1
const MAX_DYNAMIC_TECHNIQUES_GLOBAL: int = 128
const CULT_BONUS_CAP: float = 0.08
const DEFAULT_REPEAT_DECAY: float = 0.25
const DEFAULT_MAX_PER_KIND: int = 2
const _NAME_PREFIX_MOD: int = 12
const _NAME_CORE_MOD: int = 12
const _NAME_SUFFIX_MOD: int = 8
const _LINEAGE_STYLE_MOD: int = 4

## Canonical 10 personal milestone kinds (6 legacy + 4 personality-expressive additions).
const KIND_FORGE_ART_OR_RELIC := "forge_signature_art_or_relic"
const KIND_TAKE_PROTEGE := "take_protege"
const KIND_USURP_ELDER := "usurp_elder_seat"
const KIND_FOUND_BRANCH_CLAN := "found_branch_clan"
const KIND_SECLUSION_TRIAL := "seclusion_trial"
const KIND_RUIN_PILGRIMAGE := "ruin_pilgrimage"
const KIND_AVENGE_FALLEN_KIN := "avenge_fallen_kin"
const KIND_CLAIM_SECT_ELDER_SEAT := "claim_sect_elder_seat"
const KIND_ALCHEMY_GRAND_CONCOCTION := "alchemy_grand_concoction"
const KIND_PILGRIMAGE_HOLY_PEAK := "pilgrimage_holy_peak"

const ALL_KINDS: PackedStringArray = [
	KIND_FORGE_ART_OR_RELIC,
	KIND_TAKE_PROTEGE,
	KIND_USURP_ELDER,
	KIND_FOUND_BRANCH_CLAN,
	KIND_SECLUSION_TRIAL,
	KIND_RUIN_PILGRIMAGE,
	KIND_AVENGE_FALLEN_KIN,
	KIND_CLAIM_SECT_ELDER_SEAT,
	KIND_ALCHEMY_GRAND_CONCOCTION,
	KIND_PILGRIMAGE_HOLY_PEAK,
]

const _FORGED_ART_PREFIXES: PackedStringArray = [
	"Azure", "Crimson", "Jade", "Void", "Starfall", "Cloud", "Frost", "Thunder",
	"Radiant", "Obsidian", "Gilded", "Misty",
]
const _FORGED_ART_CORES: PackedStringArray = [
	"Lotus", "Dragon", "Phoenix", "Crane", "Tiger", "River", "Mountain", "Gale",
	"Moon", "Sun", "Pine", "Plum",
]
const _FORGED_ART_SUFFIXES: PackedStringArray = [
	"Sword Scripture", "Palm Canon", "Breath Sutra", "Dao Mantra",
	"Soul Method", "Fist Manual", "Sabre Form", "Mind Codex",
]
const _FORGED_RELIC_PREFIXES: PackedStringArray = [
	"Crimson", "Azure", "Starlight", "Void", "Frost", "Thunder", "Gilded", "Moonlit",
	"Obsidian", "Spirit", "Cloud", "Celestial",
]
const _FORGED_RELIC_CORES: PackedStringArray = [
	"Jade", "Lotus", "Phoenix", "Dragon", "Bronze", "Crystal", "Amber", "Cinnabar",
	"Silver", "Coral", "Crane", "Tortoise",
]
const _FORGED_RELIC_SUFFIXES: PackedStringArray = [
	"Mirror", "Bell", "Cauldron", "Seal", "Blade", "Sword",
	"Pagoda", "Banner",
]
const _FORGED_ART_PREFIXES_VI: PackedStringArray = [
	"Thanh", "Xích", "Ngọc", "Hư Không", "Tinh Lạc", "Vân", "Hàn Sương", "Cửu Lôi",
	"Quang Minh", "Huyền", "Kim", "Yên Vụ",
]
const _FORGED_ART_CORES_VI: PackedStringArray = [
	"Liên", "Long", "Phượng", "Hạc", "Hổ", "Hà", "Sơn", "Phong",
	"Nguyệt", "Nhật", "Tùng", "Mai",
]
const _FORGED_ART_SUFFIXES_VI: PackedStringArray = [
	"Kiếm Điển", "Chưởng Kinh", "Thổ Nạp Quyết", "Đạo Chân Ngôn",
	"Thần Hồn Pháp", "Quyền Phổ", "Đao Thức", "Tâm Kinh",
]
const _FORGED_RELIC_PREFIXES_VI: PackedStringArray = [
	"Xích", "Thanh", "Tinh Quang", "Hư Không", "Hàn Băng", "Thiên Lôi", "Hoàng Kim", "Minh Nguyệt",
	"Huyền Thiết", "Linh", "Bạch Vân", "Cửu Thiên",
]
const _FORGED_RELIC_CORES_VI: PackedStringArray = [
	"Ngọc", "Liên", "Phượng", "Long", "Thanh Đồng", "Thủy Tinh", "Hổ Phách", "Chu Sa",
	"Bạch Ngân", "San Hô", "Bạch Hạc", "Huyền Quy",
]
const _FORGED_RELIC_SUFFIXES_VI: PackedStringArray = [
	"Bảo Kính", "Linh Chung", "Dược Đỉnh", "Cổ Ấn", "Thần Đao", "Linh Kiếm",
	"Bảo Tháp", "Chiến Phiên",
]

const _DEFAULT_CADENCE_SCALE: float = 0.48
const _DEFAULT_DEADZONE_START: int = 32
const _DEFAULT_DEADZONE_END: int = 56
const _NPC_AGENCY_JSON_PATH: String = "res://assets/data/npc_agency.json"

const _ELDER_USURP_PROMOTION := {
	"ngoai_mon": "truong_lao",
	"noi_mon": "truong_lao",
	"chap_su": "truong_lao",
	"chan_truyen": "truong_lao",
}

const _ELDER_OR_HIGHER_RANKS := {
	"truong_lao": true,
	"tong_chu": true,
	"mon_chu": true,
	"thai_thuong": true,
	"pho_tong": true,
	"pho_tong_chu": true,
	"retired_head": true,
	"elder": true,
	"sect_master": true,
}

const _ELDER_RIVAL_RANKS := {
	"chap_su": true,
	"truong_lao": true,
	"khach_khanh": true,
}

const _HIGH_LEADERSHIP_RANKS := {
	"tong_chu": true,
	"thai_thuong": true,
	"pho_tong": true,
	"pho_tong_chu": true,
	"retired_head": true,
}

const _SENIOR_RANK_SET_FALLBACK := {
	"tong_chu": true,
	"truong_lao": true,
	"thai_thuong": true,
	"pho_tong": true,
	"pho_tong_chu": true,
	"retired_head": true,
	"khach_khanh": true,
	"chan_truyen": true,
	"chap_su": true,
}

## Initial lull-phase spread (`24` seasons = `6` years, matching the GDD `3–6 yr` natural pacing
## window so Y1200 cultivators start with realistic pre-existing quiet phases `0..23` instead of
## triggering a synchronized Y1203–Y1211 thundering herd; exact Formula M `lull_start = 12` applies
## to every actor thereafter).
const _INIT_PHASE_SPREAD_SEASONS: int = 24
## Extra quiet-season buffer for Tier-1 (`0` = exact GDD Formula M `lull_start = 12` for all Tier-0/1).
const _TIER1_LULL_EXTRA_SEASONS: int = 0

## Per-WorldDB incremental milestone scheduler & static ruin cache (`db_id -> Dictionary`).
static var _ms_cache_by_db: Dictionary = {}
static var _ms_cfg_gd_ref: Variant = null
static var _ms_cfg_cached: Dictionary = {}
static var _ms_fallback_json_cfg: Dictionary = {}


## Evicts per-WorldDB milestone scheduler caches for [param db_id] (or all DBs when `db_id < 0`).
static func evict_db_cache(db_id: int) -> void:
	if db_id < 0:
		_ms_cache_by_db.clear()
		_ms_cfg_gd_ref = null
		_ms_cfg_cached.clear()
		_ms_fallback_json_cfg.clear()
	else:
		_ms_cache_by_db.erase(db_id)


## Marks [param pid]'s packed `lull_anchor_season` stale for `milestone_eval_ready_bucket`.
static func note_dirty_anchor_pid(db: WorldDB, pid: String) -> void:
	if db == null or pid == "":
		return
	var c_v: Variant = _ms_cache_by_db.get(db.get_instance_id(), null)
	if c_v is Dictionary:
		((c_v as Dictionary)["dirty_anchor_pids"] as Dictionary)[pid] = true


static func _schedule_wait(wait_buckets: Dictionary, elig_season: int, pid: String) -> void:
	var b_v: Variant = wait_buckets.get(elig_season, null)
	if b_v is Array:
		(b_v as Array).append(pid)
	else:
		wait_buckets[elig_season] = [pid]


static func _schedule_resolve(resolve_buckets: Dictionary, resolve_season: int, pid: String) -> void:
	var b_v: Variant = resolve_buckets.get(resolve_season, null)
	if b_v is Array:
		(b_v as Array).append(pid)
	else:
		resolve_buckets[resolve_season] = [pid]


static func _add_ready_bucket(ready_buckets: Array, _t_bits: int, pid: String) -> void:
	(ready_buckets[0] as Dictionary)[pid] = true


static func _erase_ready_bucket(ready_buckets: Array, _t_bits: int, pid: String) -> void:
	(ready_buckets[0] as Dictionary).erase(pid)


static func _structural_tier01_of(
	p: Dictionary,
	pid: String,
	featured_cast_set: Dictionary,
	active_arc_pids: Dictionary,
	active_prodigy_pids: Dictionary,
	top50_pids: Dictionary,
	relic_holders: Dictionary,
	has_active_arcs: bool
) -> int:
	var r_idx: int = int(p.get("realm_index", 0))
	if r_idx >= 3 or p.get("prior_player") == true or p.get("evergreen_prodigy") == true:
		return 0
	if has_active_arcs and active_arc_pids.has(pid):
		return 0
	if not active_prodigy_pids.is_empty() and active_prodigy_pids.has(pid):
		return 0
	var ck_v: Variant = p.get("cast_key", "")
	if ck_v is String and (ck_v as String) != "":
		return 0 if featured_cast_set.has(ck_v) else 1
	if p.get("is_special_cast") == true or p.get("fixed") == true:
		return 1
	var sr_v: Variant = p.get("sect_rank", "")
	if sr_v is String and (sr_v as String) != "" and _HIGH_LEADERSHIP_RANKS.has(sr_v):
		return 0 if (sr_v as String) == "tong_chu" else 1
	if (not top50_pids.is_empty() and top50_pids.has(pid)) or (not relic_holders.is_empty() and relic_holders.has(pid)):
		return 1
	return 2


static func _track_candidate_cached(
	cache: Dictionary,
	db: WorldDB,
	pid: String,
	p: Dictionary,
	eff_tier: int,
	season_abs: int,
	lull_start: int
) -> void:
	var tracked: Dictionary = cache["tracked"] as Dictionary
	var h_phase: int = int(RngUtils.stable_hash("ms_phase:" + pid))
	var phase: int = h_phase % _INIT_PHASE_SPREAD_SEASONS
	# Pack eff_tier (bit 2), 4-season annual phase (bits 0..1), and permanent-cast/realm>=3 flag (bit 3).
	var ck_t: Variant = p.get("cast_key", "")
	var is_perm: bool = (
		(typeof(ck_t) == TYPE_STRING and (ck_t as String) != "")
		or p.get("is_special_cast") == true
		or p.get("fixed") == true
		or int(p.get("realm_index", 0)) >= 3
		or p.get("prior_player") == true
		or p.get("evergreen_prodigy") == true
	)
	var t_bits: int = ((phase & 7) << 4) | ((1 if is_perm else 0) << 3) | ((1 if eff_tier >= 1 else 0) << 2) | (phase & 3)
	tracked[pid] = t_bits
	if not is_perm:
		(cache["transient_tracked"] as Dictionary)[pid] = true
	var eff_lull_start: int = lull_start + (_TIER1_LULL_EXTRA_SEASONS if eff_tier >= 1 else 0)
	var ag_v: Variant = p.get("agent", null)
	if not (ag_v is Dictionary):
		var anchor0: int = season_abs + phase
		var ag_new := {
			"state": "IDLE_CULTIVATING",
			"tier": eff_tier,
			"sticky_tier": 2,
			"seasons_since_life_beat": 0,
			"lull_anchor_season": anchor0,
		}
		db.set_person_agent_raw(pid, ag_new, false, true)
		var is_sc_na: bool = _is_special_cast_person(p)
		var q_sc_na: int = _cast_quiet_seasons(p, season_abs) if is_sc_na else 0
		var ld_na: bool = _AgencyGuards.is_cast_low_diversity(p, is_sc_na)
		var elig_na: int = _AgencyGuards.milestone_next_wait_season_for(anchor0, eff_lull_start, season_abs, is_sc_na, q_sc_na, ld_na)
		_schedule_wait(cache["wait_buckets"] as Dictionary, maxi(season_abs + 1, elig_na), pid)
		return
	var ag: Dictionary = ag_v as Dictionary
	var ms_v: Variant = ag.get("milestone", null)
	if ms_v is Dictionary and not (ms_v as Dictionary).is_empty():
		var rs0: int = int((ms_v as Dictionary).get("resolve_season", season_abs))
		(cache["active_ms"] as Dictionary)[pid] = rs0
		_schedule_resolve(cache["resolve_buckets"] as Dictionary, rs0, pid)
		return
	if str(ag.get("arc_id", "")) != "":
		_add_ready_bucket(cache["ready_buckets"] as Array, t_bits, pid)
		return
	var anchor: int = int(ag.get("lull_anchor_season", -999999))
	if anchor <= -999999:
		# Defer missing anchor initialization to the ready-bucket evaluation loop so a cold
		# post-reload `init_scan` never mutates `lull_anchor_season` early (AC-NA-14).
		_add_ready_bucket(cache["ready_buckets"] as Array, t_bits, pid)
		return
	var is_sc_t: bool = _is_special_cast_person(p)
	var quiet_sc_t: int = _cast_quiet_seasons(p, season_abs) if is_sc_t else 0
	var ld_t: bool = _AgencyGuards.is_cast_low_diversity(p, is_sc_t)
	var elig: int = _AgencyGuards.milestone_next_wait_season_for(anchor, eff_lull_start, season_abs, is_sc_t, quiet_sc_t, ld_t)
	if elig <= season_abs:
		_add_ready_bucket(cache["ready_buckets"] as Array, t_bits, pid)
	else:
		_schedule_wait(cache["wait_buckets"] as Dictionary, elig, pid)

## Loads `assets/data/npc_agency.json` once when `gd == null` so zero milestone weights are hardcoded.
static func _load_fallback_agency_json() -> Dictionary:
	if not _ms_fallback_json_cfg.is_empty():
		return _ms_fallback_json_cfg
	if not FileAccess.file_exists(_NPC_AGENCY_JSON_PATH):
		return {}
	var raw_txt: String = FileAccess.get_file_as_string(_NPC_AGENCY_JSON_PATH)
	if raw_txt.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(raw_txt)
	if parsed is Dictionary:
		_ms_fallback_json_cfg = parsed as Dictionary
	return _ms_fallback_json_cfg


## Resolves data-driven milestone knobs and kind weights from `GameData.npc_agency()` (zero hardcoded weights).
static func _milestone_cfg(gd: GameData = null) -> Dictionary:
	if gd != null and is_same(gd, _ms_cfg_gd_ref) and not _ms_cfg_cached.is_empty():
		return _ms_cfg_cached
	var ag: Dictionary = {}
	if gd != null and gd.registry != null and gd.registry.has_file("npc_agency"):
		var raw_ag: Variant = gd.npc_agency()
		if raw_ag is Dictionary:
			ag = raw_ag as Dictionary
	if ag.is_empty() or not (ag.get("milestone_kinds", null) is Array) or (ag["milestone_kinds"] as Array).is_empty():
		var fb_ag: Dictionary = _load_fallback_agency_json()
		if ag.is_empty():
			ag = fb_ag
		elif not fb_ag.is_empty():
			var merged: Dictionary = fb_ag.duplicate(false)
			for k in ag:
				merged[k] = ag[k]
			ag = merged
	var start_s: int = maxi(1, int(ag.get("milestone_lull_start_seasons", LULL_START_SEASONS)))
	var ceil_s: int = maxi(start_s, int(ag.get("milestone_lull_ceiling_seasons", LULL_CEILING_SEASONS)))
	var cad_scale: float = clampf(float(ag.get("milestone_cadence_scale", _DEFAULT_CADENCE_SCALE)), 0.02, 2.0)
	var dz_start: int = maxi(ceil_s, int(ag.get("milestone_deadzone_ramp_start", _DEFAULT_DEADZONE_START)))
	var dz_end: int = maxi(dz_start + 1, int(ag.get("milestone_deadzone_ramp_end", _DEFAULT_DEADZONE_END)))
	var dur_min: int = maxi(1, int(ag.get("milestone_dur_min", DUR_MIN)))
	var dur_max: int = maxi(dur_min, int(ag.get("milestone_dur_max", DUR_MAX)))
	var max_forged: int = maxi(1, int(ag.get("max_forged_per_npc", MAX_FORGED_PER_NPC)))
	var max_dyn: int = maxi(0, int(ag.get("max_dynamic_techniques_global", MAX_DYNAMIC_TECHNIQUES_GLOBAL)))
	var cult_cap: float = clampf(float(ag.get("milestone_cult_bonus_cap", CULT_BONUS_CAP)), 0.0, 0.5)
	var repeat_decay: float = clampf(float(ag.get("milestone_repeat_decay", DEFAULT_REPEAT_DECAY)), 0.0, 1.0)
	var max_per_kind: int = maxi(0, int(ag.get("milestone_max_per_kind", DEFAULT_MAX_PER_KIND)))
	var raw_kinds: Array = ag.get("milestone_kinds", []) as Array if ag.get("milestone_kinds", null) is Array else []
	var kinds_cfg: Array = []
	kinds_cfg.resize(raw_kinds.size())
	for ki in raw_kinds.size():
		var kv: Variant = raw_kinds[ki]
		if kv is Dictionary:
			var kd: Dictionary = kv as Dictionary
			if kd.has("repeat_decay") and kd.has("max_per_kind"):
				kinds_cfg[ki] = kd
			else:
				var kc: Dictionary = kd.duplicate(false)
				if not kc.has("repeat_decay"):
					kc["repeat_decay"] = repeat_decay
				if not kc.has("max_per_kind"):
					kc["max_per_kind"] = max_per_kind
				kinds_cfg[ki] = kc
		else:
			kinds_cfg[ki] = kv
	var out_cfg := {
		"lull_start": start_s,
		"lull_ceiling": ceil_s,
		"cadence_scale": cad_scale,
		"deadzone_start": dz_start,
		"deadzone_end": dz_end,
		"dur_min": dur_min,
		"dur_max": dur_max,
		"max_forged_per_npc": max_forged,
		"max_dynamic_techniques_global": max_dyn,
		"cult_bonus_cap": cult_cap,
		"repeat_decay": repeat_decay,
		"max_per_kind": max_per_kind,
		"milestone_kinds": kinds_cfg,
	}
	if gd != null:
		_ms_cfg_gd_ref = gd
		_ms_cfg_cached = out_cfg
	return out_cfg


static func _words_share_syllable(a: String, b: String) -> bool:
	var sa: String = a.strip_edges().to_lower()
	var sb: String = b.strip_edges().to_lower()
	if sa == "" or sb == "":
		return false
	var pa: PackedStringArray = sa.split(" ", false)
	var pb: PackedStringArray = sb.split(" ", false)
	for wa in pa:
		for wb in pb:
			if wa == wb:
				return true
	return false


static func _avoid_doubled_prefix_idx(
	is_relic: bool, surname: String, p_idx: int, c_idx: int, s_idx: int
) -> int:
	var p_en: PackedStringArray = _FORGED_RELIC_PREFIXES if is_relic else _FORGED_ART_PREFIXES
	var c_en: PackedStringArray = _FORGED_RELIC_CORES if is_relic else _FORGED_ART_CORES
	var s_en: PackedStringArray = _FORGED_RELIC_SUFFIXES if is_relic else _FORGED_ART_SUFFIXES
	var p_vi: PackedStringArray = _FORGED_RELIC_PREFIXES_VI if is_relic else _FORGED_ART_PREFIXES_VI
	var c_vi: PackedStringArray = _FORGED_RELIC_CORES_VI if is_relic else _FORGED_ART_CORES_VI
	var s_vi: PackedStringArray = _FORGED_RELIC_SUFFIXES_VI if is_relic else _FORGED_ART_SUFFIXES_VI
	var n_p: int = p_en.size()
	var ci: int = posmod(c_idx, c_en.size())
	var si: int = posmod(s_idx, s_en.size())
	var base_pi: int = posmod(p_idx, n_p)
	for step in n_p:
		var cand: int = (base_pi + step) % n_p
		if (
			_words_share_syllable(surname, p_vi[cand])
			or _words_share_syllable(surname, p_en[cand])
			or _words_share_syllable(p_vi[cand], c_vi[ci])
			or _words_share_syllable(p_en[cand], c_en[ci])
			or _words_share_syllable(p_vi[cand], s_vi[si])
			or _words_share_syllable(p_en[cand], s_en[si])
		):
			continue
		return cand
	return base_pi


## Deterministically composes a clean display name from forged `name_parts` (`p`, `c`, `s`, `k`, `surname`).
static func compose_forged_name(name_parts: Dictionary) -> String:
	if name_parts.is_empty():
		return ""
	var is_relic: bool = str(name_parts.get("k", "art")).strip_edges().to_lower() == "relic"
	var p_arr: PackedStringArray = _FORGED_RELIC_PREFIXES if is_relic else _FORGED_ART_PREFIXES
	var c_arr: PackedStringArray = _FORGED_RELIC_CORES if is_relic else _FORGED_ART_CORES
	var s_arr: PackedStringArray = _FORGED_RELIC_SUFFIXES if is_relic else _FORGED_ART_SUFFIXES
	var sn: String = str(name_parts.get("surname", "")).strip_edges()
	var ci: int = posmod(int(name_parts.get("c", 0)), c_arr.size())
	var si: int = posmod(int(name_parts.get("s", 0)), s_arr.size())
	var pi: int = _avoid_doubled_prefix_idx(is_relic, sn, int(name_parts.get("p", 0)), ci, si)
	var p_txt: String = p_arr[pi]
	var c_txt: String = c_arr[ci]
	var s_txt: String = s_arr[si]
	if _words_share_syllable(p_txt, c_txt) or s_txt.to_lower().contains(c_txt.to_lower()):
		c_txt = ""
	var parts := PackedStringArray()
	if sn != "":
		parts.append(sn)
	parts.append(p_txt)
	if c_txt != "":
		parts.append(c_txt)
	parts.append(s_txt)
	return " ".join(parts).strip_edges()


static func _effective_cadence_scale(lull_seasons: int, cadence_scale: float, dz_start: int, dz_end: int) -> float:
	if lull_seasons <= dz_start:
		return cadence_scale
	var span: float = float(maxi(1, dz_end - dz_start))
	var t: float = clampf(float(lull_seasons - dz_start) / span, 0.0, 1.0)
	return lerpf(cadence_scale, 1.0, t)


static func _is_special_cast_person(p: Dictionary) -> bool:
	if bool(p.get("is_special_cast", false)) or bool(p.get("fixed", false)):
		return true
	var ck_v: Variant = p.get("cast_key", "")
	return ck_v is String and not (ck_v as String).strip_edges().is_empty()


## Pure deterministic wake-up season for `wait_buckets` so continuous runs and cold post-reload
## `init_scan` schedules agree identically across all quiet-life Special Cast actors (Cycle 7c).
static func _milestone_next_wait_season(
	anchor: int, eff_lull_start: int, season_abs: int, is_sc: bool, quiet_sc: int
) -> int:
	var next_w: int = anchor + eff_lull_start
	if is_sc:
		var reach56: int = season_abs + maxi(0, 56 - quiet_sc)
		var w_alt56: int = maxi(anchor + 8, reach56)
		var w_alt72: int = season_abs + maxi(0, 72 - quiet_sc)
		var w_alt: int = mini(w_alt56, w_alt72)
		if w_alt < next_w:
			next_w = w_alt
	return next_w


## Ledger kinds guaranteed to register as canonical watched biography life-beats (excluding
## `sect_join`, `sect_defect`, `great_war`, `sworn_bond`, `marriage`, `divorced` which may emit
## uncounted `tie_formed`/`war_declared` events and otherwise mask >25y silence voids).
const _QUIET_RESET_LEDGER_KINDS := {
	"breakthrough": true,
	"milestone_climax": true,
	"arc_climax": true,
	"relic_forged": true,
	"forged_art": true,
	"relic_claimed": true,
	"lineage_founded": true,
	"betrayal": true,
	"sect_elder": true,
	"widowed": true,
}

static func _cast_quiet_seasons_cached(p: Dictionary, pid: String, season_abs: int, ll_cache: Dictionary) -> int:
	if not _is_special_cast_person(p): return 0
	var ll_v: Variant = p.get("life_ledger", null)
	var has_ll: bool = ll_v is Array and not (ll_v as Array).is_empty()
	var ll_n: int = (ll_v as Array).size() if has_ll else 0
	var ll_t: Variant = (ll_v as Array)[ll_n - 1] if has_ll else null
	var ll_h: Variant = (ll_v as Array)[0] if has_ll else null
	var cv: Variant = ll_cache.get(pid, null)
	if cv is Array:
		var ce: Array = cv as Array
		if is_same(ce[0], ll_v) and int(ce[1]) == ll_n and is_same(ce[2], ll_t) and is_same(ce[3], ll_h):
			return maxi(0, season_abs - int(ce[4]))
	var last_s: int = maxi(4800, int(p.get("born_year", 1200)) * 4)
	if has_ll:
		for raw_e in ll_v as Array:
			if raw_e is Dictionary and _QUIET_RESET_LEDGER_KINDS.has(str((raw_e as Dictionary).get("kind", ""))):
				var es: int = int((raw_e as Dictionary).get("y", 0)) * 4 + int((raw_e as Dictionary).get("sn", 0))
				if es > last_s: last_s = es
	ll_cache[pid] = [ll_v, ll_n, ll_t, ll_h, last_s]
	return maxi(0, season_abs - last_s)


## Returns seasons elapsed since a living Special Cast member's last permanent `life_ledger` beat
## (0 for non-cast NPCs). Grounded strictly in canonical life-beat `life_ledger` entries so pruned
## routine spars and uncounted `tie_formed`/`sect_join`/`great_war` rows never mask a biography
## silence gap (`random_cast_bios_max_gap_years <= 25y`).
static func _cast_quiet_seasons(p: Dictionary, season_abs: int) -> int:
	if not _is_special_cast_person(p):
		return 0
	var last_s: int = maxi(4800, int(p.get("born_year", 1200)) * 4)
	var ll_v: Variant = p.get("life_ledger", null)
	if ll_v is Array:
		for raw_e in ll_v as Array:
			if raw_e is Dictionary:
				var ed: Dictionary = raw_e as Dictionary
				var ek: String = str(ed.get("kind", ""))
				if not _QUIET_RESET_LEDGER_KINDS.has(ek):
					continue
				var es: int = int(ed.get("y", 0)) * 4 + int(ed.get("sn", 0))
				if es > last_s:
					last_s = es
	return maxi(0, season_abs - last_s)


## Deterministic quiet-period cadence multiplier for Special Cast members silent `>= 16y` (`64` seasons).
static func _cast_quiet_cadence_mult(quiet_s: int) -> float:
	if quiet_s >= 80:
		return 3.0
	if quiet_s >= 72:
		return 2.5
	if quiet_s >= 56:
		return 2.0
	return 1.0


## Computes quiet-life cast trigger probability:
## - `< 56s` (`14y`): standard Formula M cadence (no override).
## - `56..71s` (`14..17.75y`): `>= 0.50` seasonal roll once `lull >= 8` (`2y` cooldown so active cast p50 stays >= 3.0y).
## - `>= 72s` (`18y`): `1.0` guaranteed roll (bypasses `PROB_CEILING` & lull wait so bio & watched max gap stay `<= 22y`).
static func _cast_quiet_trigger_prob(base_p_trig: float, quiet_s: int, lull_s: int) -> float:
	if quiet_s >= 72:
		return 1.0
	if quiet_s >= 56 and lull_s >= 8:
		return clampf(maxf(base_p_trig, 0.50), 0.0, PROB_CEILING)
	return clampf(base_p_trig, 0.0, PROB_CEILING)


## Formula M (`design/gdd/npc-agency-and-arcs.md` #51): returns deterministic lull-breaker trigger
## probability in `[0.0, 0.95]`, reading `milestone_lull_start_seasons` (`12`) and
## `milestone_lull_ceiling_seasons` (`28`) from `GameData.npc_agency()` when supplied.
static func milestone_trigger_prob(
	seasons_since_life_beat: int, arc_tempo_mult: float = 1.0, gd: GameData = null
) -> float:
	var cfg: Dictionary = _milestone_cfg(gd)
	var start_s: int = int(cfg["lull_start"])
	var ceil_s: int = maxi(start_s, int(cfg["lull_ceiling"]))
	if seasons_since_life_beat < start_s:
		return 0.0
	var denom: float = float(maxi(1, ceil_s - start_s + 1))
	var base_p: float = minf(
		PROB_CEILING, (float(seasons_since_life_beat - start_s + 1) / denom) * PROB_CEILING
	)
	return clampf(base_p * clampf(arc_tempo_mult, 0.5, 2.5), 0.0, PROB_CEILING)


## Advances one season of Lull-Breaker 2-Beat Personal Milestones across living Tier-0 and Tier-1
## agents inside `S8.3` (`< 1.5 ms` budget; zero `session.rng` draws; zero `observer_watched` reads).
##
## Returns `{started: int, resolved: int, yielded: int, event_ids: Array[String]}`.
static var _ms_ready_params: Dictionary = {}
static var _ms_resolve_params: Dictionary = {}
static var _ms_launch_params: Dictionary = {}
static var _ms_fp_params: Dictionary = {}

static func step_season(
	db: WorldDB,
	tier_ctx: Dictionary,
	season_abs: int,
	year: int,
	s_idx: int,
	money: Variant = null,
	gd: GameData = null,
	recent_beat_pids: Dictionary = {}
) -> Dictionary:
	var out_events: Array[String] = []
	var started_n: int = 0
	var resolved_n: int = 0
	var yielded_n: int = 0
	if db == null:
		return {"started": 0, "resolved": 0, "yielded": 0, "event_ids": out_events}

	var ms_cfg: Dictionary = _milestone_cfg(gd)
	var lull_start: int = int(ms_cfg["lull_start"])
	var lull_ceil: int = maxi(lull_start, int(ms_cfg["lull_ceiling"]))
	var lull_denom: float = float(maxi(1, lull_ceil - lull_start + 1))
	var cadence_scale: float = float(ms_cfg["cadence_scale"])
	var dz_start: int = int(ms_cfg["deadzone_start"])
	var dz_end: int = int(ms_cfg["deadzone_end"])
	var kinds_cfg: Array = ms_cfg["milestone_kinds"] as Array
	var max_forged_npc: int = int(ms_cfg["max_forged_per_npc"])
	var tempo_mult: float = clampf(_storyteller_arc_tempo_mult(db), 0.5, 2.5)
	var ruin_pilg_mult: float = _DynamicAges.active_modifier(db, "ruin_pilgrimage_mult", gd)
	var people_tbl: Dictionary = db.table_view("people")
	if people_tbl.is_empty():
		return {"started": 0, "resolved": 0, "yielded": 0, "event_ids": out_events}

	# Read-only notable Tier-0/1 context sets (NEVER consulting observer_watched, memorials, or
	# `strong_tie_pids` so eligibility is 100% identical between Native and Forced-GDScript
	# and avoids bloating ~2,500 ordinary Tier-2 cultivators into personal milestones).
	var featured_cast_set: Dictionary = tier_ctx.get("featured_cast_set", {}) as Dictionary if tier_ctx.get("featured_cast_set") is Dictionary else {}
	var active_arc_pids: Dictionary = tier_ctx.get("active_arc_pids", {}) as Dictionary if tier_ctx.get("active_arc_pids") is Dictionary else {}
	var active_prodigy_pids: Dictionary = tier_ctx.get("active_prodigy_pids", {}) as Dictionary if tier_ctx.get("active_prodigy_pids") is Dictionary else {}
	var top50_pids: Dictionary = tier_ctx.get("top50_rating_pids", {}) as Dictionary if tier_ctx.get("top50_rating_pids") is Dictionary else {}
	var has_tier01_override: bool = tier_ctx.get("tier01_pids", null) is Array
	var relic_holders: Dictionary = (
		db.relic_owner_pids_view()
		if (not has_tier01_override and people_tbl.size() >= 256)
		else (tier_ctx.get("unique_relic_holders", {}) as Dictionary if tier_ctx.get("unique_relic_holders") is Dictionary else {})
	)
	var has_active_arcs: bool = not active_arc_pids.is_empty()
	var has_recent_beats: bool = not recent_beat_pids.is_empty()

	var rng := RandomNumberGenerator.new()
	var to_resolve: Array[String] = []
	var to_launch: Array[String] = []
	var use_bucket_cache: bool = (not has_tier01_override) and people_tbl.size() >= 256
	var db_cache: Dictionary = {}
	var nat_maint_out: Dictionary = {}

	if use_bucket_cache:
		var db_id: int = db.get_instance_id()
		var cache_v: Variant = _ms_cache_by_db.get(db_id, null)
		var need_init_scan: bool = false
		if cache_v is Dictionary and int((cache_v as Dictionary).get("lull_start", -1)) == lull_start:
			db_cache = cache_v as Dictionary
		else:
			if _ms_cache_by_db.size() >= 16:
				_ms_cache_by_db.clear()
			db_cache = {
				"tracked": {},
				"transient_tracked": {},
				"active_ms": {},
				"resolve_buckets": {},
				"wait_buckets": {},
				"ready_buckets": [{}, {}, {}, {}, {}, {}, {}, {}, {}],
				"lull_start": lull_start,
				"last_slots_n": 0,
				"last_refresh_year": year,
				"static_ruin_n": -1,
				"static_ruin_places": [],
				"static_ruin_entries": [],
				"cast_ll_cache": {},
				"dirty_anchor_pids": {},
			}
			_ms_cache_by_db[db_id] = db_cache
			need_init_scan = true

		var tracked: Dictionary = db_cache["tracked"] as Dictionary
		var active_ms: Dictionary = db_cache["active_ms"] as Dictionary
		var resolve_buckets: Dictionary = db_cache["resolve_buckets"] as Dictionary
		var wait_buckets: Dictionary = db_cache["wait_buckets"] as Dictionary
		var ready_buckets: Array = db_cache["ready_buckets"] as Array

		# Fast incremental birth capture + O(SoA ints + sects) structural promotion refresh +
		# bucket maintenance + cur_ready evaluation — all in ONE single C++ call when native!
		var slot_recs: Array = db.slot_records_view()
		var cur_slots_n: int = slot_recs.size()
		var prev_slots_n: int = int(db_cache["last_slots_n"])
		var sects_tbl_ms: Dictionary = db.table_view("sects")
		var transient_tracked: Dictionary = db_cache["transient_tracked"] as Dictionary
		var used_nat_maint: bool = false
		if WorldSimBackend.is_native_available() and db.is_people_soa_ready() and db.is_agency_native_ready():
			var w_arcs_ms_v: Variant = db.table_view("world").get(WorldDB.NPC_ARCS_RECORD_ID, null)
			var arcs_act_ms: Array = (
				(w_arcs_ms_v as Dictionary)["active"] as Array
				if w_arcs_ms_v is Dictionary and (w_arcs_ms_v as Dictionary).get("active", null) is Array
				else []
			)
			var rp_m: Dictionary = _ms_ready_params
			rp_m["do_maint"] = true
			rp_m["init_full_scan"] = need_init_scan
			rp_m["arcs_active"] = arcs_act_ms
			rp_m["cur_ready"] = ready_buckets[0]
			rp_m["active_ms"] = active_ms
			rp_m["tracked"] = tracked
			rp_m["transient_tracked"] = transient_tracked
			rp_m["people_tbl"] = people_tbl
			rp_m["sects_tbl"] = sects_tbl_ms
			rp_m["active_arc_pids"] = active_arc_pids
			rp_m["featured_cast_set"] = featured_cast_set
			rp_m["active_prodigy_pids"] = active_prodigy_pids
			rp_m["top50_pids"] = top50_pids
			rp_m["relic_holders"] = relic_holders
			rp_m["recent_beat_pids"] = recent_beat_pids
			rp_m["wait_buckets"] = wait_buckets
			rp_m["resolve_buckets"] = resolve_buckets
			rp_m["season_abs"] = season_abs
			rp_m["b_lull_start"] = lull_start
			rp_m["tier1_extra"] = _TIER1_LULL_EXTRA_SEASONS
			rp_m["lull_denom"] = lull_denom
			rp_m["tempo_mult"] = tempo_mult
			rp_m["cadence_scale"] = cadence_scale
			rp_m["deadzone_start"] = dz_start
			rp_m["deadzone_end"] = dz_end
			rp_m["init_phase_spread"] = _INIT_PHASE_SPREAD_SEASONS
			rp_m["db_id"] = db_id
			rp_m["slot_recs"] = slot_recs
			rp_m["person_slot"] = db.person_slots_view()
			rp_m["prev_slots_n"] = prev_slots_n
			rp_m["s2_rlm"] = db.s2_realm_view()
			rp_m["s2_fl"] = db.s2_flags_view()
			rp_m["slot_ids"] = db.slot_ids_view()
			rp_m["do_pick_kinds"] = true
			rp_m["max_forged_npc"] = max_forged_npc
			rp_m["ruin_pilg_mult"] = ruin_pilg_mult
			rp_m["milestone_kinds"] = kinds_cfg
			var dirty_anc: Dictionary = db_cache["dirty_anchor_pids"] as Dictionary
			if not dirty_anc.is_empty():
				rp_m["dirty_anchor_pids"] = dirty_anc
			var nat_m: Dictionary = WorldSimBackend.milestone_eval_ready_bucket(rp_m)
			rp_m.clear()
			if not nat_m.is_empty():
				dirty_anc.clear()
				used_nat_maint = true
				nat_maint_out = nat_m
				db_cache["last_slots_n"] = cur_slots_n
				yielded_n += int(nat_m.get("yielded_n", 0))
				for tl_s in nat_m["to_launch"] as PackedStringArray:
					to_launch.append(tl_s)
				for tr_s in nat_m["to_resolve"] as PackedStringArray:
					to_resolve.append(tr_s)
				var na_pids: PackedStringArray = nat_m["need_agent_init"] as PackedStringArray
				if not na_pids.is_empty():
					var na_ancs: PackedInt32Array = nat_m["need_agent_anchors"] as PackedInt32Array
					var na_tiers: PackedInt32Array = nat_m.get("need_agent_tiers", PackedInt32Array()) as PackedInt32Array
					var has_tiers: bool = na_tiers.size() == na_pids.size()
					for nai in na_pids.size():
						db.set_person_agent_raw(na_pids[nai], {
							"state": "IDLE_CULTIVATING",
							"tier": na_tiers[nai] if has_tiers else 0,
							"sticky_tier": 2,
							"seasons_since_life_beat": 0,
							"lull_anchor_season": na_ancs[nai],
						}, false, true)
		if not used_nat_maint:
			if need_init_scan:
				var liv_init: Array = db.living_raw() if db.is_living_index_ready() else people_tbl.values()
				for raw_p in liv_init:
					if not (raw_p is Dictionary):
						continue
					var pi: Dictionary = raw_p as Dictionary
					if pi.get("alive") != true or pi.get("is_beast") == true or pi.get("is_player") == true:
						continue
					var pid_v: Variant = pi.get("id", null)
					if not (pid_v is String) or (pid_v as String) == "":
						continue
					var pid_i: String = pid_v as String
					var et_i: int = _structural_tier01_of(
						pi, pid_i, featured_cast_set, active_arc_pids, active_prodigy_pids, top50_pids, relic_holders, false
					)
					var has_ms_i: bool = false
					if et_i > 1:
						var ag_iv: Variant = pi.get("agent", null)
						if typeof(ag_iv) == TYPE_DICTIONARY and (ag_iv as Dictionary).has("milestone"):
							var ms_iv: Variant = (ag_iv as Dictionary)["milestone"]
							has_ms_i = typeof(ms_iv) == TYPE_DICTIONARY and not (ms_iv as Dictionary).is_empty()
					if et_i <= 1 or has_ms_i:
						_track_candidate_cached(db_cache, db, pid_i, pi, mini(et_i, 1), season_abs, lull_start)
				db_cache["last_slots_n"] = cur_slots_n
				prev_slots_n = cur_slots_n
			if cur_slots_n > prev_slots_n:
				for sl_i in range(prev_slots_n, cur_slots_n):
					var rec_sl: Variant = slot_recs[sl_i]
					if typeof(rec_sl) != TYPE_DICTIONARY:
						continue
					var psl: Dictionary = rec_sl as Dictionary
					if psl.get("alive") != true or psl.get("is_beast") == true or psl.get("is_player") == true:
						continue
					var sl_id_v: Variant = psl.get("id", null)
					if typeof(sl_id_v) != TYPE_STRING:
						continue
					var sl_id: String = sl_id_v as String
					if sl_id == "" or tracked.has(sl_id):
						continue
					var et_sl: int = _structural_tier01_of(
						psl, sl_id, featured_cast_set, active_arc_pids, active_prodigy_pids, top50_pids, relic_holders, false
					)
					if et_sl <= 1:
						_track_candidate_cached(db_cache, db, sl_id, psl, et_sl, season_abs, lull_start)
				db_cache["last_slots_n"] = cur_slots_n
			if db.is_people_soa_ready():
				var s2_rlm: PackedInt32Array = db.s2_realm_view()
				var s2_fl: PackedByteArray = db.s2_flags_view()
				var slot_ids_sp: PackedStringArray = db.slot_ids_view()
				var nat_r3: Variant = WorldSimBackend.milestone_spring_scan_realm3(s2_rlm, s2_fl, slot_ids_sp, tracked)
				if nat_r3 is PackedInt32Array:
					for sl_sp in nat_r3 as PackedInt32Array:
						var sp_id: String = slot_ids_sp[sl_sp]
						var sp_rec: Variant = slot_recs[sl_sp]
						if typeof(sp_rec) == TYPE_DICTIONARY:
							var spd: Dictionary = sp_rec as Dictionary
							if spd.get("alive") == true and spd.get("is_beast") != true and spd.get("is_player") != true and int(spd.get("realm_index", 0)) >= 3:
								_track_candidate_cached(db_cache, db, sp_id, spd, 0, season_abs, lull_start)
				else:
					var n_sp: int = mini(s2_rlm.size(), mini(s2_fl.size(), slot_ids_sp.size()))
					for sl_sp in n_sp:
						if (s2_fl[sl_sp] & 7) == 1:
							var sp_id: String = slot_ids_sp[sl_sp]
							if sp_id != "" and not tracked.has(sp_id):
								var sp_rec: Variant = slot_recs[sl_sp]
								if typeof(sp_rec) == TYPE_DICTIONARY:
									var spd: Dictionary = sp_rec as Dictionary
									if spd.get("alive") == true and spd.get("is_beast") != true and spd.get("is_player") != true:
										var et_sp: int = _structural_tier01_of(
											spd, sp_id, featured_cast_set, active_arc_pids, active_prodigy_pids, top50_pids, relic_holders, false
										)
										if et_sp <= 1:
											_track_candidate_cached(db_cache, db, sp_id, spd, et_sp, season_abs, lull_start)
			else:
				var liv_sp: Array = db.living_raw() if db.is_living_index_ready() else people_tbl.values()
				for raw_sp in liv_sp:
					if typeof(raw_sp) != TYPE_DICTIONARY:
						continue
					var spd2: Dictionary = raw_sp as Dictionary
					if spd2.get("alive") != true or spd2.get("is_beast") == true or spd2.get("is_player") == true:
						continue
					var sp_id2_v: Variant = spd2.get("id", null)
					if typeof(sp_id2_v) == TYPE_STRING and (sp_id2_v as String) != "" and not tracked.has(sp_id2_v):
						var et_sp2: int = _structural_tier01_of(
							spd2, sp_id2_v as String, featured_cast_set, active_arc_pids, active_prodigy_pids, top50_pids, relic_holders, false
						)
						if et_sp2 <= 1:
							_track_candidate_cached(db_cache, db, sp_id2_v as String, spd2, et_sp2, season_abs, lull_start)
			for raw_sk_ms in sects_tbl_ms:
				var raw_srec: Variant = sects_tbl_ms[raw_sk_ms]
				if typeof(raw_srec) != TYPE_DICTIONARY:
					continue
				var lid_v: Variant = (raw_srec as Dictionary).get("leader_id", null)
				if typeof(lid_v) == TYPE_STRING and (lid_v as String) != "" and not tracked.has(lid_v):
					var lrec_v: Variant = people_tbl.get(lid_v, null)
					if typeof(lrec_v) == TYPE_DICTIONARY:
						var lrec: Dictionary = lrec_v as Dictionary
						if lrec.get("alive") == true and lrec.get("is_beast") != true and lrec.get("is_player") != true:
							_track_candidate_cached(db_cache, db, lid_v as String, lrec, 0, season_abs, lull_start)

			# Prune transient non-permanent entries (~80-140 PIDs: top50, relic holders, prodigies,
			# non-permanent leaders) that dropped below Tier-0/1 so continuous tracked membership stays
			# 100% bit-identical to a fresh post-reload cache!
			if not transient_tracked.is_empty():
				var drop_tr: Array[String] = []
				for raw_tpid in transient_tracked:
					var tpid: String = raw_tpid as String
					if not tracked.has(tpid):
						drop_tr.append(tpid)
						continue
					if active_ms.has(tpid):
						continue
					var tpv: Variant = people_tbl.get(tpid, null)
					if typeof(tpv) != TYPE_DICTIONARY:
						drop_tr.append(tpid)
						_erase_ready_bucket(ready_buckets, int(tracked[tpid]), tpid)
						tracked.erase(tpid)
						continue
					var tp: Dictionary = tpv as Dictionary
					if tp.get("alive") != true or tp.get("is_beast") == true or tp.get("is_player") == true:
						drop_tr.append(tpid)
						_erase_ready_bucket(ready_buckets, int(tracked[tpid]), tpid)
						tracked.erase(tpid)
						continue
					if _structural_tier01_of(
						tp, tpid, featured_cast_set, active_arc_pids, active_prodigy_pids, top50_pids, relic_holders, false
					) > 1:
						drop_tr.append(tpid)
						_erase_ready_bucket(ready_buckets, int(tracked[tpid]), tpid)
						tracked.erase(tpid)
				for dt_s in drop_tr:
					transient_tracked.erase(dt_s)

			# Merge small dynamic Tier-0/1 sets O(small) (never permanently track active_arc_pids: arc
			# actors cannot launch milestones during an arc and drop back to Tier-2 once their arc ends!).
			var dyn_specs: Array = [[active_prodigy_pids, 0], [top50_pids, 1], [relic_holders, 1]]
			for dyn_spec in dyn_specs:
				var ds: Dictionary = (dyn_spec as Array)[0] as Dictionary
				var ds_tier: int = int((dyn_spec as Array)[1])
				if ds.is_empty():
					continue
				for raw_dpid in ds:
					var dpid: String = raw_dpid as String if raw_dpid is String else str(raw_dpid)
					if dpid == "" or tracked.has(dpid):
						continue
					var dpv: Variant = people_tbl.get(dpid, null)
					if dpv is Dictionary:
						var dp: Dictionary = dpv as Dictionary
						if dp.get("alive") == true and dp.get("is_beast") != true and dp.get("is_player") != true:
							_track_candidate_cached(db_cache, db, dpid, dp, ds_tier, season_abs, lull_start)

			# Yield active milestones when an emergent arc claimed the actor (except Special Cast
			# quiet-lull bypass at >= 72s / 18y, matching C++ `milestone_eval_ready_bucket` #7b).
			if has_active_arcs and not active_ms.is_empty():
				for raw_apid in active_arc_pids:
					var apid: String = raw_apid as String if raw_apid is String else str(raw_apid)
					if active_ms.has(apid):
						var apv: Variant = people_tbl.get(apid, null)
						if apv is Dictionary:
							var ap_d: Dictionary = apv as Dictionary
							if _is_special_cast_person(ap_d) and _cast_quiet_seasons(ap_d, season_abs) >= 72:
								continue
							var aag_v: Variant = ap_d.get("agent", null)
							if aag_v is Dictionary and (aag_v as Dictionary).has("milestone"):
								(aag_v as Dictionary).erase("milestone")
								yielded_n += 1
						active_ms.erase(apid)
						_add_ready_bucket(ready_buckets, int(tracked.get(apid, 0)), apid)

			# Reset lull anchor for tracked Tier-0/1 actors who experienced a major life beat this season.
			# Verify structural Tier-0/1 status on non-permanent/untracked beat actors so continuous vs
			# reloaded cache membership never diverges on beat-driven lull resets.
			if has_recent_beats:
				for raw_bpid in recent_beat_pids:
					var bpid: String = raw_bpid as String if raw_bpid is String else str(raw_bpid)
					if active_ms.has(bpid):
						continue
					if has_active_arcs and active_arc_pids.has(bpid):
						continue
					var bpv: Variant = people_tbl.get(bpid, null)
					if not (bpv is Dictionary):
						continue
					var bp: Dictionary = bpv as Dictionary
					if bp.get("alive") != true or bp.get("is_beast") == true or bp.get("is_player") == true:
						continue
					if not tracked.has(bpid):
						var et_b: int = _structural_tier01_of(
							bp, bpid, featured_cast_set, active_arc_pids, active_prodigy_pids, top50_pids, relic_holders, false
						)
						if et_b > 1:
							continue
						_track_candidate_cached(db_cache, db, bpid, bp, et_b, season_abs, lull_start)
						if active_ms.has(bpid):
							continue
					else:
						var b_tb_chk: int = int(tracked[bpid])
						if (b_tb_chk & 8) == 0 and _structural_tier01_of(
							bp, bpid, featured_cast_set, active_arc_pids, active_prodigy_pids, top50_pids, relic_holders, false
						) > 1:
							_erase_ready_bucket(ready_buckets, b_tb_chk, bpid)
							tracked.erase(bpid)
							continue
					var bag_v: Variant = bp.get("agent", null)
					if bag_v is Dictionary:
						var bag: Dictionary = bag_v as Dictionary
						if str(bag.get("arc_id", "")) != "":
							continue
						bag["seasons_since_life_beat"] = 0
						bag["lull_anchor_season"] = season_abs
					var b_tbits: int = int(tracked[bpid])
					var b_is_sc: bool = _is_special_cast_person(bp)
					var b_quiet_sc: int = _cast_quiet_seasons(bp, season_abs) if b_is_sc else 0
					var b_extra: int = _TIER1_LULL_EXTRA_SEASONS if (b_tbits & 4) != 0 else 0
					var b_ld: bool = _AgencyGuards.is_cast_low_diversity(bp, b_is_sc)
					var b_next_w: int = _AgencyGuards.milestone_next_wait_season_for(
						season_abs, lull_start + b_extra, season_abs, b_is_sc, b_quiet_sc, b_ld
					)
					if b_next_w > season_abs:
						_erase_ready_bucket(ready_buckets, b_tbits, bpid)
						_schedule_wait(wait_buckets, b_next_w, bpid)
					else:
						_add_ready_bucket(ready_buckets, b_tbits, bpid)

			# Check active milestones due to resolve this season O(due) via resolve_buckets!
			if not resolve_buckets.is_empty():
				var due_r_keys: Array[int] = []
				for raw_rk in resolve_buckets:
					var rk_i: int = int(raw_rk)
					if rk_i <= season_abs:
						due_r_keys.append(rk_i)
				for rk_i in due_r_keys:
					var r_arr: Array = resolve_buckets[rk_i] as Array
					resolve_buckets.erase(rk_i)
					for raw_mpid in r_arr:
						var mpid: String = raw_mpid as String
						if not active_ms.has(mpid):
							continue
						var res_s: int = int(active_ms[mpid])
						if season_abs < res_s:
							continue
						var mpv: Variant = people_tbl.get(mpid, null)
						if typeof(mpv) != TYPE_DICTIONARY:
							active_ms.erase(mpid)
							continue
						var mp: Dictionary = mpv as Dictionary
						if mp.get("alive") != true or mp.get("is_beast") == true or mp.get("is_player") == true:
							active_ms.erase(mpid)
							continue
						var mag_v: Variant = mp.get("agent", null)
						if typeof(mag_v) != TYPE_DICTIONARY:
							active_ms.erase(mpid)
							continue
						var mag: Dictionary = mag_v as Dictionary
						if str(mag.get("arc_id", "")) != "":
							if not (_is_special_cast_person(mp) and _cast_quiet_seasons(mp, season_abs) >= 72):
								if mag.has("milestone"):
									mag.erase("milestone")
									yielded_n += 1
								active_ms.erase(mpid)
								_add_ready_bucket(ready_buckets, int(tracked.get(mpid, 0)), mpid)
								continue
						var m_dict_v: Variant = mag.get("milestone", null)
						if typeof(m_dict_v) != TYPE_DICTIONARY or (m_dict_v as Dictionary).is_empty():
							active_ms.erase(mpid)
							continue
						to_resolve.append(mpid)

			# Requeue dirty anchors (e.g. arc end shifted lull_anchor_season earlier than wait_buckets)
			var dirty_fb: Dictionary = db_cache["dirty_anchor_pids"] as Dictionary
			for raw_dp in dirty_fb:
				var dp_s: String = raw_dp as String
				if tracked.has(dp_s) and not active_ms.has(dp_s):
					_add_ready_bucket(ready_buckets, int(tracked[dp_s]), dp_s)
			dirty_fb.clear()

			# Promote due wait buckets (normally just wait_buckets[season_abs]) into ready_buckets.
			var due_keys: Array[int] = []
			for raw_bk in wait_buckets:
				var bk: int = int(raw_bk)
				if bk <= season_abs:
					due_keys.append(bk)
			for bk in due_keys:
				var b_arr: Array = wait_buckets[bk] as Array
				wait_buckets.erase(bk)
				for bpid_v in b_arr:
					var bpid_s: String = bpid_v as String
					if tracked.has(bpid_s) and not active_ms.has(bpid_s):
						_add_ready_bucket(ready_buckets, int(tracked[bpid_s]), bpid_s)

			# Evaluate all ready Tier-0/1 actors every season (GDScript fallback when native disabled).
			for b_idx in [0]:
				var cur_ready: Dictionary = ready_buckets[b_idx] as Dictionary
				if cur_ready.is_empty():
					continue
				var is_t1_b: bool = false
				var b_lull_start: int = lull_start
				var drop_ready: Array[String] = []
				var drop_tracked: Array[String] = []
				for raw_rpid in cur_ready:
					var rpid: String = raw_rpid as String
					if active_ms.has(rpid):
						drop_ready.append(rpid)
						continue
					var rpv: Variant = people_tbl.get(rpid, null)
					if typeof(rpv) != TYPE_DICTIONARY:
						drop_ready.append(rpid)
						drop_tracked.append(rpid)
						continue
					var rp: Dictionary = rpv as Dictionary
					if rp.get("alive") != true or rp.get("is_beast") == true or rp.get("is_player") == true:
						drop_ready.append(rpid)
						drop_tracked.append(rpid)
						continue
					if has_active_arcs and active_arc_pids.has(rpid):
						if _is_special_cast_person(rp) and _cast_quiet_seasons(rp, season_abs) >= 72:
							to_launch.append(rpid)
						continue
					if (int(tracked.get(rpid, 0)) & 8) == 0 and _structural_tier01_of(
						rp, rpid, featured_cast_set, active_arc_pids, active_prodigy_pids, top50_pids, relic_holders, false
					) > 1:
						drop_ready.append(rpid)
						drop_tracked.append(rpid)
						continue
					var rag_v: Variant = rp.get("agent", null)
					if typeof(rag_v) != TYPE_DICTIONARY:
						var phase_r: int = int(RngUtils.stable_hash("ms_phase:" + rpid) % _INIT_PHASE_SPREAD_SEASONS)
						var anc_r: int = season_abs + phase_r
						db.set_person_agent_raw(rpid, {
							"state": "IDLE_CULTIVATING",
							"tier": 1 if is_t1_b else 0,
							"sticky_tier": 2,
							"seasons_since_life_beat": 0,
							"lull_anchor_season": anc_r,
						}, false, true)
						drop_ready.append(rpid)
						var is_sc_rn: bool = _is_special_cast_person(rp)
						var q_sc_rn: int = _cast_quiet_seasons(rp, season_abs) if is_sc_rn else 0
						var ld_rn: bool = _AgencyGuards.is_cast_low_diversity(rp, is_sc_rn)
						var elig_rn: int = _AgencyGuards.milestone_next_wait_season_for(anc_r, b_lull_start, season_abs, is_sc_rn, q_sc_rn, ld_rn)
						_schedule_wait(wait_buckets, maxi(season_abs + 1, elig_rn), rpid)
						continue
					var rag: Dictionary = rag_v as Dictionary
					if str(rag.get("arc_id", "")) != "":
						if _is_special_cast_person(rp) and _cast_quiet_seasons(rp, season_abs) >= 72:
							to_launch.append(rpid)
						continue
					var rms_v: Variant = rag.get("milestone", null)
					if typeof(rms_v) == TYPE_DICTIONARY and not (rms_v as Dictionary).is_empty():
						var rs_ext: int = int((rms_v as Dictionary).get("resolve_season", season_abs))
						active_ms[rpid] = rs_ext
						drop_ready.append(rpid)
						if season_abs >= rs_ext:
							to_resolve.append(rpid)
						else:
							_schedule_resolve(resolve_buckets, rs_ext, rpid)
						continue
					var anchor_r: int = int(rag.get("lull_anchor_season", -999999))
					var lull_r: int
					if anchor_r <= -999999:
						var sslb_r: int = int(rag.get("seasons_since_life_beat", 0))
						if sslb_r <= 0 and _INIT_PHASE_SPREAD_SEASONS > 1:
							var phase_r2: int = int(RngUtils.stable_hash("ms_phase:" + rpid) % _INIT_PHASE_SPREAD_SEASONS)
							anchor_r = season_abs + phase_r2
							lull_r = -phase_r2
						else:
							lull_r = sslb_r + 1
							anchor_r = season_abs - lull_r
						rag["lull_anchor_season"] = anchor_r
					else:
						lull_r = season_abs - anchor_r
					var is_sc_r: bool = _is_special_cast_person(rp)
					var quiet_sc_r: int = _cast_quiet_seasons(rp, season_abs) if is_sc_r else 0
					var ld_r: bool = _AgencyGuards.is_cast_low_diversity(rp, is_sc_r)
					var ew_r: int = _AgencyGuards.effective_ms_lull_start(rp, b_lull_start, is_sc_r)
					var q_elig_r: bool = (quiet_sc_r >= (46 if ld_r else 72)) or (quiet_sc_r >= (36 if ld_r else 56) and lull_r >= (5 if ld_r else 8))
					if lull_r < ew_r and not q_elig_r:
						drop_ready.append(rpid)
						var next_w_r: int = _AgencyGuards.milestone_next_wait_season_for(anchor_r, b_lull_start, season_abs, is_sc_r, quiet_sc_r, ld_r)
						_schedule_wait(wait_buckets, maxi(season_abs + 1, next_w_r), rpid)
						continue
					var eff_lull_r: int = maxi(lull_r, ew_r) if q_elig_r else lull_r
					var base_p: float = minf(PROB_CEILING, (float(eff_lull_r - ew_r + 1) / lull_denom) * PROB_CEILING)
					var eff_cad: float = _effective_cadence_scale(eff_lull_r, cadence_scale, dz_start, dz_end)
					var q_mult_r: float = _cast_quiet_cadence_mult(quiet_sc_r)
					var p_trig: float = _AgencyGuards.cast_quiet_trigger_prob_for(base_p * tempo_mult * eff_cad * q_mult_r, quiet_sc_r, lull_r, ld_r)
					if p_trig >= 1.0:
						to_launch.append(rpid)
					elif p_trig > 0.0:
						rng.seed = RngUtils.stable_hash("milestone:" + rpid + ":" + str(season_abs))
						if rng.randf() < p_trig:
							to_launch.append(rpid)
				for dr in drop_ready:
					cur_ready.erase(dr)
				for dt in drop_tracked:
					tracked.erase(dt)
	else:
		# Direct scan for small synthetic worlds (< 256 people) or explicit tier01_pids overrides.
		var src_list: Array
		var tier01_override: Variant = tier_ctx.get("tier01_pids", null)
		if tier01_override is Array:
			src_list = tier01_override as Array
		else:
			src_list = db.living_raw() if db.is_living_index_ready() else people_tbl.values()

		for raw_item in src_list:
			var p: Dictionary
			var pid: String
			if raw_item is String:
				pid = raw_item as String
				var pv: Variant = people_tbl.get(pid, null)
				if not (pv is Dictionary):
					continue
				p = pv as Dictionary
			elif raw_item is Dictionary:
				p = raw_item as Dictionary
				var pid_v: Variant = p.get("id", null)
				if not (pid_v is String):
					continue
				pid = pid_v as String
			else:
				continue

			if pid == "" or p.get("alive") != true or p.get("is_beast") == true or p.get("is_player") == true:
				continue

			var ag_v: Variant = p.get("agent", null)
			var has_ag: bool = ag_v is Dictionary
			var ag: Dictionary = ag_v as Dictionary if has_ag else {}

			var eff_tier: int = 2
			if has_ag and has_tier01_override and int(ag.get("tier", 2)) <= 1:
				eff_tier = int(ag.get("tier", 2))
			if eff_tier > 1:
				eff_tier = _structural_tier01_of(
					p, pid, featured_cast_set, active_arc_pids, active_prodigy_pids, top50_pids, relic_holders, has_active_arcs
				)
			if eff_tier > 1:
				continue

			var in_arc: bool = (
				(has_active_arcs and active_arc_pids.has(pid))
				or (has_ag and str(ag.get("arc_id", "")) != "")
			)
			var has_ms: bool = has_ag and ag.get("milestone", null) is Dictionary and not (ag["milestone"] as Dictionary).is_empty()

			if in_arc:
				var q_sc_in: int = _cast_quiet_seasons(p, season_abs) if _is_special_cast_person(p) else 0
				if q_sc_in >= 72:
					if has_ms:
						var ms_in: Dictionary = ag["milestone"] as Dictionary
						if season_abs >= int(ms_in.get("resolve_season", season_abs)):
							to_resolve.append(pid)
					else:
						to_launch.append(pid)
					continue
				if has_ms:
					ag.erase("milestone")
					yielded_n += 1
				continue

			if has_ms:
				var ms: Dictionary = ag["milestone"] as Dictionary
				if season_abs >= int(ms.get("resolve_season", season_abs)):
					to_resolve.append(pid)
				continue

			if not has_ag:
				ag = {
					"state": "IDLE_CULTIVATING",
					"tier": eff_tier,
					"sticky_tier": 2,
					"seasons_since_life_beat": 0,
					"lull_anchor_season": season_abs,
				}
				db.set_person_agent_raw(pid, ag, false, true)
				continue

			if has_recent_beats and recent_beat_pids.has(pid):
				ag["seasons_since_life_beat"] = 0
				ag["lull_anchor_season"] = season_abs
				continue

			var anchor: int = int(ag.get("lull_anchor_season", -999999))
			var lull: int
			if anchor <= -999999:
				lull = int(ag.get("seasons_since_life_beat", 0)) + 1
				ag["lull_anchor_season"] = season_abs - lull
			else:
				lull = maxi(1, season_abs - anchor)
			var is_sc_2: bool = _is_special_cast_person(p)
			var quiet_sc2: int = _cast_quiet_seasons(p, season_abs) if is_sc_2 else 0
			var ld_2: bool = _AgencyGuards.is_cast_low_diversity(p, is_sc_2)
			var ew_2: int = _AgencyGuards.effective_ms_lull_start(p, lull_start, is_sc_2)
			var quiet_eligible2: bool = (quiet_sc2 >= (46 if ld_2 else 72)) or (quiet_sc2 >= (36 if ld_2 else 56) and lull >= (5 if ld_2 else 8))
			if lull >= ew_2 or quiet_eligible2:
				var eff_lull2: int = maxi(lull, ew_2) if quiet_eligible2 else lull
				var base_p2: float = minf(PROB_CEILING, (float(eff_lull2 - ew_2 + 1) / lull_denom) * PROB_CEILING)
				var eff_cad2: float = _effective_cadence_scale(eff_lull2, cadence_scale, dz_start, dz_end)
				var q_mult2: float = _cast_quiet_cadence_mult(quiet_sc2)
				var p_trig2: float = _AgencyGuards.cast_quiet_trigger_prob_for(base_p2 * tempo_mult * eff_cad2 * q_mult2, quiet_sc2, lull, ld_2)
				if p_trig2 >= 1.0:
					to_launch.append(pid)
				elif p_trig2 > 0.0:
					rng.seed = RngUtils.stable_hash("milestone:" + pid + ":" + str(season_abs))
					if rng.randf() < p_trig2:
						to_launch.append(pid)

	# Process resolutions and launches in canonical sorted PID order using a lazy per-kind
	# seasonal candidate cache (uses sect members index directly instead of scanning all 5,000 living!).
	var chosen_launch_kinds: Dictionary = {}
	var need_protege_sects: Dictionary = {}
	var need_protege_locs: Dictionary = {}
	var need_elder_sects: Dictionary = {}
	var need_ruin: bool = false
	var has_ruin_resolve_s: bool = true
	if not nat_maint_out.is_empty():
		need_protege_sects = nat_maint_out["need_protege_sects"] as Dictionary
		need_protege_locs = nat_maint_out["need_protege_locs"] as Dictionary
		need_elder_sects = nat_maint_out["need_elder_sects"] as Dictionary
		need_ruin = bool(nat_maint_out.get("need_ruin", false))
		has_ruin_resolve_s = bool(nat_maint_out.get("has_ruin_resolve", false))
		chosen_launch_kinds = nat_maint_out.get("chosen_kinds", {}) as Dictionary
	else:
		if not to_resolve.is_empty():
			to_resolve.sort()
			for rpid_c in to_resolve:
				var pr_v: Variant = people_tbl.get(rpid_c, null)
				if pr_v is Dictionary:
					var pr_d: Dictionary = pr_v as Dictionary
					var ag_c: Variant = pr_d.get("agent", null)
					if ag_c is Dictionary and (ag_c as Dictionary).get("milestone") is Dictionary:
						var rk_c: String = str(((ag_c as Dictionary)["milestone"] as Dictionary).get("kind", ""))
						if rk_c == KIND_TAKE_PROTEGE:
							var ps_r: String = str(pr_d.get("sect_id", "")).strip_edges()
							if ps_r != "":
								need_protege_sects[ps_r] = true
							else:
								var pl_r: String = str(pr_d.get("location_id", "")).strip_edges()
								if pl_r != "":
									need_protege_locs[pl_r] = true
						elif rk_c == KIND_USURP_ELDER or rk_c == KIND_CLAIM_SECT_ELDER_SEAT:
							var es_r: String = str(pr_d.get("sect_id", "")).strip_edges()
							if es_r != "":
								need_elder_sects[es_r] = true
		if not to_launch.is_empty():
			to_launch.sort()
			var nat_pk: Dictionary = WorldSimBackend.milestone_pick_kinds_batch(
				people_tbl, PackedStringArray(to_launch), season_abs, max_forged_npc, ruin_pilg_mult, kinds_cfg
			)
			if not nat_pk.is_empty():
				chosen_launch_kinds = nat_pk["chosen_kinds"] as Dictionary
				var nps_d: Dictionary = nat_pk["need_protege_sects"] as Dictionary
				for k_nps in nps_d:
					need_protege_sects[k_nps] = true
				var npl_d: Dictionary = nat_pk["need_protege_locs"] as Dictionary
				for k_npl in npl_d:
					need_protege_locs[k_npl] = true
				var nes_d: Dictionary = nat_pk["need_elder_sects"] as Dictionary
				for k_nes in nes_d:
					need_elder_sects[k_nes] = true
				if bool(nat_pk["need_ruin"]):
					need_ruin = true
			else:
				for lpid_c in to_launch:
					var pl_v: Variant = people_tbl.get(lpid_c, null)
					if pl_v is Dictionary:
						var pl_d: Dictionary = pl_v as Dictionary
						var ck_l: String = _pick_milestone_kind(db, pl_d, lpid_c, season_abs, max_forged_npc, gd, ruin_pilg_mult, rng)
						chosen_launch_kinds[lpid_c] = ck_l
						if ck_l == KIND_TAKE_PROTEGE:
							var ps_l: String = str(pl_d.get("sect_id", "")).strip_edges()
							if ps_l != "":
								need_protege_sects[ps_l] = true
							else:
								var pl_l: String = str(pl_d.get("location_id", "")).strip_edges()
								if pl_l != "":
									need_protege_locs[pl_l] = true
						elif ck_l == KIND_USURP_ELDER or ck_l == KIND_CLAIM_SECT_ELDER_SEAT:
							var es_l: String = str(pl_d.get("sect_id", "")).strip_edges()
							if es_l != "":
								need_elder_sects[es_l] = true
						elif ck_l == KIND_RUIN_PILGRIMAGE or ck_l == KIND_PILGRIMAGE_HOLY_PEAK:
							need_ruin = true

	var season_cache: Dictionary = {}
	if not need_protege_sects.is_empty() or not need_protege_locs.is_empty() or not need_elder_sects.is_empty() or need_ruin:
		season_cache = _build_season_lookup_cache(db, need_protege_sects, need_protege_locs, need_elder_sects, need_ruin, db_cache)
	season_cache["_ms_cfg"] = ms_cfg
	season_cache["_rng"] = rng
	season_cache["_people_tbl"] = people_tbl
	season_cache["_places_tbl"] = db.table_view("places")
	var w_led_chk: Variant = db.table_view("world").get(WorldLedgers.WORLD_ID, null)
	if w_led_chk is Dictionary:
		season_cache["_w_led"] = w_led_chk as Dictionary
	var has_active_ruins_s: bool = (
		w_led_chk is Dictionary
		and (w_led_chk as Dictionary).get("ruins", null) is Array
		and not ((w_led_chk as Dictionary)["ruins"] as Array).is_empty()
	)
	season_cache["_has_ruins"] = has_active_ruins_s
	season_cache["_fast_ret"] = true
	season_cache["_skip_intent_event"] = use_bucket_cache

	var use_nat_ms_ev: bool = WorldSimBackend.is_native_available() and not db.has_event_signal_listeners()
	var taken_proteges_s: Dictionary = {}
	season_cache["_taken_proteges"] = taken_proteges_s
	if not to_resolve.is_empty():
		var active_ms_r: Dictionary = db_cache["active_ms"] as Dictionary if use_bucket_cache else {}
		var wait_b_r: Dictionary = db_cache["wait_buckets"] as Dictionary if use_bucket_cache else {}
		var tracked_r: Dictionary = db_cache["tracked"] as Dictionary if use_bucket_cache else {}
		var resolve_gd: Array[String] = to_resolve
		if not resolve_gd.is_empty():
			# Process in contiguous chunks of pure-seclusion/no-ruin vs GDScript resolves to preserve 100% EXACT event ID order!
			var idx_r: int = 0
			var n_rgd: int = resolve_gd.size()
			var ev_tbl_r: Dictionary = db.table_view("events")
			var ev_ix_r: Dictionary = db.event_index_view()
			var ev_ix_ok_r: bool = db.is_event_index_ready()
			var next_id_r: Dictionary = db.next_id_view()
			var places_tbl_r: Dictionary = season_cache["_places_tbl"] as Dictionary
			var cult_cap_r: float = float(ms_cfg["cult_bonus_cap"])
			var max_dyn_r: int = int(ms_cfg["max_dynamic_techniques_global"])
			var elder_riv_r: Dictionary = season_cache.get("elder_rivals_by_sect", {}) as Dictionary
			var w_led_r: Dictionary = season_cache["_w_led"] as Dictionary if (season_cache.has("_w_led") and (season_cache["_w_led"] as Dictionary).has("dynamic_techniques_count")) else {}
			var can_forge_nat_r: bool = not w_led_r.is_empty() and (money is MoneyLedger or (money == null and db.count(WorldEconomy.TABLE) == 0 and not db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS)))
			var can_clan_nat_r: bool = can_forge_nat_r and (w_led_r.get("dao_lineages", null) is Dictionary) and people_tbl.size() >= 256
			var has_dp_r: bool = db.has_dirty_purses()
			var ag_nat_r: bool = db.is_agency_native_ready()
			var pslot_r: Dictionary = db.person_slots_view() if (has_dp_r or can_clan_nat_r or ag_nat_r) else {}
			var pb_r: PackedFloat64Array = db.purse_buf_view() if has_dp_r else PackedFloat64Array()
			var pd_r: PackedByteArray = db.purse_dirty_view() if has_dp_r else PackedByteArray()
			var trait_cat_r: Dictionary = (
				NpcTraits.catalogue(gd)
				if (gd != null and gd.registry != null and gd.registry.has_file(NpcTraits.FILE))
				else {}
			)
			var active_ruin_keys_r: Dictionary = {}
			if has_active_ruins_s and w_led_r.get("ruins", null) is Array:
				for raw_ru_k in w_led_r["ruins"] as Array:
					if raw_ru_k is Dictionary:
						var rk_id: String = str((raw_ru_k as Dictionary).get("id", "")).strip_edges()
						if rk_id != "":
							active_ruin_keys_r[rk_id] = true
						var rk_pl: String = str((raw_ru_k as Dictionary).get("place_id", "")).strip_edges()
						if rk_pl != "":
							active_ruin_keys_r[rk_pl] = true
			var res_p: Dictionary = _ms_resolve_params
			if use_nat_ms_ev:
				res_p["mode"] = "resolve_pure"
				res_p["events_tbl"] = ev_tbl_r
				res_p["event_index"] = ev_ix_r
				res_p["event_index_ok"] = ev_ix_ok_r
				res_p["next_id"] = next_id_r
				res_p["people_tbl"] = people_tbl
				res_p["places_tbl"] = places_tbl_r
				res_p["season_abs"] = season_abs
				res_p["year"] = year
				res_p["s_idx"] = s_idx
				res_p["cult_cap"] = cult_cap_r
				res_p["has_ruins"] = has_active_ruins_s
				res_p["max_forged_npc"] = max_forged_npc
				res_p["max_dyn_tech"] = max_dyn_r
				res_p["elder_rivals_by_sect"] = elder_riv_r
				res_p["w_led"] = w_led_r
				res_p["has_money"] = money is MoneyLedger
				res_p["has_dirty_purses"] = has_dp_r
				res_p["pslot"] = pslot_r
				res_p["purse_buf"] = pb_r
				res_p["purse_dirty"] = pd_r
				res_p["trait_cat"] = trait_cat_r
				res_p["db_id"] = db.get_instance_id() if ag_nat_r else 0
				if can_clan_nat_r:
					res_p["lineages"] = w_led_r["dao_lineages"] as Dictionary
					res_p["holders_idx"] = _DaoLineages.holders_index_view(db)
					res_p["player_id"] = db.player_id()
				else:
					res_p.erase("lineages")
					res_p.erase("holders_idx")
				if use_bucket_cache:
					res_p["active_ms"] = active_ms_r
					res_p["wait_buckets"] = wait_b_r
					res_p["tracked"] = tracked_r
					res_p["lull_start"] = lull_start
					res_p["tier1_extra"] = _TIER1_LULL_EXTRA_SEASONS
				else:
					res_p.erase("active_ms")
					res_p.erase("wait_buckets")
					res_p.erase("tracked")
			if use_nat_ms_ev and n_rgd > 0:
				var run_all := PackedStringArray(resolve_gd)
				var delve_lt_map: Dictionary = {}
				if has_active_ruins_s and has_ruin_resolve_s and money != null:
					for dr_pid in run_all:
						var dp_v: Variant = people_tbl.get(dr_pid, null)
						if typeof(dp_v) != TYPE_DICTIONARY:
							continue
						var dp_d: Dictionary = dp_v as Dictionary
						var dag_v: Variant = dp_d.get("agent", null)
						if typeof(dag_v) != TYPE_DICTIONARY:
							continue
						var dms_v: Variant = (dag_v as Dictionary).get("milestone", null)
						if typeof(dms_v) != TYPE_DICTIONARY:
							continue
						var dms: Dictionary = dms_v as Dictionary
						if str(dms.get("kind", "")) != KIND_RUIN_PILGRIMAGE:
							continue
						var ms_rid: String = str(dms.get("ruin_id", "")).strip_edges()
						var d_tid: String = str(dms.get("target_id", "")).strip_edges()
						var d_plid: String = str(dms.get("place_id", dp_d.get("location_id", ""))).strip_edges()
						var r_tgt: String = ms_rid if ms_rid != "" else (d_tid if d_tid != "" else d_plid)
						if r_tgt != "" and (active_ruin_keys_r.is_empty() or active_ruin_keys_r.has(r_tgt)):
							var dres: Dictionary = _DynamicAges.resolve_ruin_delve(db, r_tgt, dr_pid, money, season_abs, gd)
							delve_lt_map[dr_pid] = float(dres.get("total_paid", 0.0)) if bool(dres.get("ok", false)) else 0.0
						else:
							delve_lt_map[dr_pid] = 0.0
				res_p["delve_lt_by_pid"] = delve_lt_map
				res_p["lin_cache_valid"] = false
				var p_sub: int = 0
				while p_sub < n_rgd:
					var sub_arr: PackedStringArray = run_all if p_sub == 0 else run_all.slice(p_sub)
					res_p["pids"] = sub_arr
					var n_sub: Dictionary = WorldSimBackend.milestone_commit_events_batch(res_p)
					var ok_eids: PackedStringArray = n_sub.get("event_ids", PackedStringArray()) as PackedStringArray
					resolved_n += ok_eids.size()
					for eid_ok in ok_eids:
						if eid_ok != "":
							out_events.append(eid_ok)
					var cp_s: PackedStringArray = n_sub.get("cult_pids", PackedStringArray()) as PackedStringArray
					var cd_s: PackedFloat64Array = n_sub.get("cult_deltas", PackedFloat64Array()) as PackedFloat64Array
					for ci_s in cp_s.size():
						db.add_s2_tie_cult_pct(cp_s[ci_s], cd_s[ci_s])
					var mdp_s: PackedStringArray = n_sub.get("mem_dirty_pids", PackedStringArray()) as PackedStringArray
					var s2d_s: PackedStringArray = n_sub.get("s2_dirty_pids", PackedStringArray()) as PackedStringArray
					var s2o_s: PackedStringArray = n_sub.get("s2_only_dirty_pids", PackedStringArray()) as PackedStringArray
					var agd_s: PackedStringArray = n_sub.get("ag_dirty_pids", PackedStringArray()) as PackedStringArray
					if not mdp_s.is_empty() or not s2d_s.is_empty() or not s2o_s.is_empty() or not agd_s.is_empty():
						db.mark_milestone_dirty_batch(mdp_s, s2d_s, s2o_s, agd_s)
					if can_clan_nat_r and not s2o_s.is_empty():
						_DaoLineages.invalidate_role_index(db.get_instance_id())
					var bp_s: PackedStringArray = n_sub.get("burn_pids", PackedStringArray()) as PackedStringArray
					if not bp_s.is_empty() and money is MoneyLedger:
						var bc_s: PackedFloat64Array = n_sub.get("burn_costs", PackedFloat64Array()) as PackedFloat64Array
						(money as MoneyLedger).burn_npc_batch(bp_s, bc_s, "milestone_forge")
					var ren_lins_s: PackedStringArray = n_sub.get("renown_lins", PackedStringArray()) as PackedStringArray
					for rl_s in ren_lins_s:
						_DaoLineages.add_renown(db, rl_s, 15.0, false)
					var fbs: PackedStringArray = n_sub.get("fallback_pids", PackedStringArray()) as PackedStringArray
					if fbs.is_empty():
						idx_r = n_rgd
						break
					var fb_pid: String = fbs[0]
					var fb_idx: int = p_sub
					while fb_idx < n_rgd and run_all[fb_idx] != fb_pid:
						fb_idx += 1
					var lin_sz_before: int = (w_led_r["dao_lineages"] as Dictionary).size() if can_clan_nat_r else -1
					var res_fb: Dictionary = resolve_milestone(db, fb_pid, season_abs, year, s_idx, money, gd, season_cache)
					var lin_sz_after: int = (w_led_r["dao_lineages"] as Dictionary).size() if can_clan_nat_r else -1
					var fb_out_s: String = str(res_fb.get("outcome", ""))
					if fb_out_s == "took_protege":
						var tp_id: String = str(res_fb.get("target_id", ""))
						if tp_id != "":
							taken_proteges_s[tp_id] = true
					res_p["lin_cache_valid"] = (
						lin_sz_before == lin_sz_after
						and fb_out_s == "sought_protege"
					)
					if use_bucket_cache:
						active_ms_r.erase(fb_pid)
					if bool(res_fb.get("resolved", false)):
						resolved_n += 1
						if use_bucket_cache:
							var r_extra3: int = _TIER1_LULL_EXTRA_SEASONS if (int(tracked_r.get(fb_pid, 0)) & 4) != 0 else 0
							var fp_d: Variant = people_tbl.get(fb_pid, null)
							var f_is_sc: bool = fp_d is Dictionary and _is_special_cast_person(fp_d as Dictionary)
							var f_qsc: int = _cast_quiet_seasons(fp_d as Dictionary, season_abs) if f_is_sc else 0
							var f_ld: bool = f_is_sc and _AgencyGuards.is_cast_low_diversity(fp_d as Dictionary, true)
							var f_wk: int = maxi(season_abs + 1, _AgencyGuards.milestone_next_wait_season_for(season_abs, lull_start + r_extra3, season_abs, f_is_sc, f_qsc, f_ld))
							_schedule_wait(wait_b_r, f_wk, fb_pid)
						var reid_fb: String = str(res_fb.get("event_id", ""))
						if reid_fb != "":
							out_events.append(reid_fb)
					p_sub = fb_idx + 1
					idx_r = p_sub
			while idx_r < n_rgd:
				var rpid: String = resolve_gd[idx_r]
				idx_r += 1
				var res: Dictionary = resolve_milestone(db, rpid, season_abs, year, s_idx, money, gd, season_cache)
				if use_bucket_cache:
					active_ms_r.erase(rpid)
				if bool(res.get("resolved", false)):
					resolved_n += 1
					if use_bucket_cache:
						var r_extra: int = _TIER1_LULL_EXTRA_SEASONS if (int(tracked_r.get(rpid, 0)) & 4) != 0 else 0
						var rp_d: Variant = people_tbl.get(rpid, null)
						var r_is_sc: bool = rp_d is Dictionary and _is_special_cast_person(rp_d as Dictionary)
						var r_qsc: int = _cast_quiet_seasons(rp_d as Dictionary, season_abs) if r_is_sc else 0
						var r_ld: bool = r_is_sc and _AgencyGuards.is_cast_low_diversity(rp_d as Dictionary, true)
						var r_wk: int = maxi(season_abs + 1, _AgencyGuards.milestone_next_wait_season_for(season_abs, lull_start + r_extra, season_abs, r_is_sc, r_qsc, r_ld))
						_schedule_wait(wait_b_r, r_wk, rpid)
					var reid: String = str(res.get("event_id", ""))
					if reid != "":
						out_events.append(reid)

			res_p.clear()

	if not to_launch.is_empty():
		var active_ms_l: Dictionary = db_cache["active_ms"] as Dictionary if use_bucket_cache else {}
		var resolve_b_l: Dictionary = db_cache["resolve_buckets"] as Dictionary if use_bucket_cache else {}
		var wait_b_l: Dictionary = db_cache["wait_buckets"] as Dictionary if use_bucket_cache else {}
		var ready_b_l: Array = db_cache["ready_buckets"] as Array if use_bucket_cache else []
		var tracked_l: Dictionary = db_cache["tracked"] as Dictionary if use_bucket_cache else {}
		# ADR-0002-safe Relational Lull-Breaker (`#7b`): for Special Cast members parked in a slow arc
		# (>= 72s quiet) OR rolling a generic solo milestone, strongly prefer a 1-season relational beat
		# (disciple coaching, rival clash, spouse/sworn-kin moment, or sect council drama) so
		# `watched_max_gap <= 25y` AND `milestones_pct_of_watched_beats <= 35%` without touching `observer_watched`.
		var rel_rng := RandomNumberGenerator.new()
		var sects_tbl_rel: Dictionary = db.table_view("sects")
		var cast_ll_c: Dictionary = db_cache.get("cast_ll_cache", {}) as Dictionary if use_bucket_cache else {}
		var scan_res: Dictionary = WorldSimBackendExt.milestone_scan_lull_and_launch(
			db, to_launch, people_tbl, sects_tbl_rel, active_arc_pids, chosen_launch_kinds, season_abs,
			use_nat_ms_ev, use_bucket_cache, cast_ll_c
		)
		var remaining_launch: Array[String] = []
		for r_pid in scan_res.get("remaining_launch", PackedStringArray()) as PackedStringArray:
			remaining_launch.append(r_pid)
		var rel_pids_s: PackedStringArray = scan_res.get("rel_pids", PackedStringArray()) as PackedStringArray
		var rel_kinds_s: PackedStringArray = scan_res.get("rel_kinds", PackedStringArray()) as PackedStringArray
		var rel_parts_s: PackedStringArray = scan_res.get("rel_partners", PackedStringArray()) as PackedStringArray
		var rel_arcs_s: PackedByteArray = scan_res.get("rel_in_arc", PackedByteArray()) as PackedByteArray
		var had_gd_fb: bool = bool(scan_res.get("gd_fallback", false))
		var re_added: bool = false
		for ri_s in rel_pids_s.size():
			var r_pid: String = rel_pids_s[ri_s]
			var lp: Dictionary = people_tbl[r_pid] as Dictionary
			var in_arc_l: bool = rel_arcs_s[ri_s] != 0
			var pre_rk: String = rel_kinds_s[ri_s]
			var rel_res: Dictionary = _fire_relational_lull_beat(
				db, lp, r_pid, season_abs, year, s_idx, people_tbl, sects_tbl_rel, rel_rng, in_arc_l,
				"" if pre_rk == "__need_gd_fallback__" else pre_rk, rel_parts_s[ri_s]
			)
			if bool(rel_res.get("fired", false)):
				started_n += 1; resolved_n += 1
				var rel_eid: String = str(rel_res.get("event_id", ""))
				if rel_eid != "": out_events.append(rel_eid)
				if use_bucket_cache and not in_arc_l:
					var tb_rel: int = int(tracked_l.get(r_pid, 0))
					_erase_ready_bucket(ready_b_l, tb_rel, r_pid)
					var rel_extra: int = _TIER1_LULL_EXTRA_SEASONS if (tb_rel & 4) != 0 else 0
					var rel_ld: bool = _AgencyGuards.is_cast_low_diversity(lp, true)
					_schedule_wait(wait_b_l, maxi(season_abs + 1, _AgencyGuards.milestone_next_wait_season_for(season_abs, lull_start + rel_extra, season_abs, true, 0, rel_ld)), r_pid)
			elif not in_arc_l:
				remaining_launch.append(r_pid); re_added = true
		if re_added and remaining_launch.size() > 1:
			remaining_launch.sort()
		var nat_blocked_prot: Dictionary = scan_res.get("blocked_proteges_by_master", {}) as Dictionary
		to_launch = remaining_launch
		var ev_tbl_l: Dictionary = db.table_view("events")
		var ev_ix_l: Dictionary = db.event_index_view()
		var ev_ix_ok_l: bool = db.is_event_index_ready()
		var next_id_l: Dictionary = db.next_id_view()
		var places_tbl_l: Dictionary = season_cache["_places_tbl"] as Dictionary
		var dur_min_l: int = int(ms_cfg["dur_min"])
		var dur_max_l: int = int(ms_cfg["dur_max"])
		var max_dyn_l: int = int(ms_cfg["max_dynamic_techniques_global"])
		var dyn_cnt_l: int = int((season_cache["_w_led"] as Dictionary).get("dynamic_techniques_count", 0)) if season_cache.has("_w_led") else 0
		var idx_l: int = 0
		var n_lgd: int = to_launch.size()
		if use_nat_ms_ev and n_lgd > 0:
			var launch_psa := PackedStringArray(to_launch)
			var p_st: int = 0
			var has_da_l: bool = bool(season_cache.get("has_dirty_age", db.has_dirty_ages()))
			var soa_ok_l: bool = db.is_people_soa_ready()
			var s2_ages_l: PackedFloat64Array = (season_cache["s2_ages"] as PackedFloat64Array) if (season_cache.has("s2_ages") and not (season_cache["s2_ages"] as PackedFloat64Array).is_empty()) else (db.s2_age_view() if (has_da_l or soa_ok_l) else PackedFloat64Array())
			var s2_dirty_l: PackedByteArray = (season_cache["s2_dirty"] as PackedByteArray) if season_cache.has("s2_dirty") else (db.s2_age_dirty_view() if has_da_l else PackedByteArray())
			var pslot_l: Dictionary = (season_cache["pslot"] as Dictionary) if season_cache.has("pslot") else db.person_slots_view()
			var has_dp_l: bool = db.has_dirty_purses()
			var pb_l: PackedFloat64Array = db.purse_buf_view() if has_dp_l else PackedFloat64Array()
			var pd_l: PackedByteArray = db.purse_dirty_view() if has_dp_l else PackedByteArray()
			var prot_s_l: Dictionary = season_cache.get("protege_by_sect", {}) as Dictionary
			var prot_loc_l: Dictionary = season_cache.get("protege_by_loc", {}) as Dictionary
			var eld_s_l: Dictionary = season_cache.get("elder_rivals_by_sect", {}) as Dictionary
			var ruin_e_l: Array = season_cache.get("ruin_entries", []) as Array
			var lch_p: Dictionary = _ms_launch_params
			lch_p["mode"] = "start_all"
			lch_p["db_id"] = db.get_instance_id() if db.is_agency_native_ready() else 0
			lch_p["slot_ids"] = db.slot_ids_view() if soa_ok_l else PackedStringArray()
			lch_p["slot_recs"] = db.slot_records_view() if soa_ok_l else []
			lch_p["s2_rlm"] = db.s2_realm_view() if soa_ok_l else PackedInt32Array()
			lch_p["s2_parent_slot"] = db.s2_parent_slot_view() if soa_ok_l else PackedInt32Array()
			lch_p["taken_proteges"] = taken_proteges_s
			var blocked_prot_by_m: Dictionary = nat_blocked_prot
			if had_gd_fb or re_added or not db.is_tie_index_ready():
				blocked_prot_by_m = {}
				for lpid_bp in to_launch:
					if str(chosen_launch_kinds.get(lpid_bp, "")) == KIND_TAKE_PROTEGE:
						var mp_v: Variant = people_tbl.get(lpid_bp, null)
						if mp_v is Dictionary:
							var bset: Dictionary = _blocked_protege_set(db, lpid_bp, mp_v as Dictionary)
							if not bset.is_empty():
								blocked_prot_by_m[lpid_bp] = bset
			_AgencyGuards.merge_pending_tie_queue_blocks(db, blocked_prot_by_m)
			season_cache["_blocked_proteges_by_master"] = blocked_prot_by_m
			lch_p["blocked_proteges_by_master"] = blocked_prot_by_m
			lch_p["chosen_kinds"] = chosen_launch_kinds
			lch_p["events_tbl"] = ev_tbl_l
			lch_p["event_index"] = ev_ix_l
			lch_p["event_index_ok"] = ev_ix_ok_l
			lch_p["next_id"] = next_id_l
			lch_p["people_tbl"] = people_tbl
			lch_p["places_tbl"] = places_tbl_l
			lch_p["season_abs"] = season_abs
			lch_p["year"] = year
			lch_p["s_idx"] = s_idx
			lch_p["dur_min"] = dur_min_l
			lch_p["dur_max"] = dur_max_l
			lch_p["max_dyn_tech"] = max_dyn_l
			lch_p["dyn_cnt_ro"] = dyn_cnt_l
			lch_p["protege_by_sect"] = prot_s_l
			lch_p["protege_by_loc"] = prot_loc_l
			lch_p["elder_rivals_by_sect"] = eld_s_l
			lch_p["ruin_entries"] = ruin_e_l
			lch_p["has_dirty_age"] = has_da_l
			lch_p["s2_ages"] = s2_ages_l
			lch_p["s2_dirty"] = s2_dirty_l
			lch_p["pslot"] = pslot_l
			lch_p["has_dirty_purses"] = has_dp_l
			lch_p["purse_buf"] = pb_l
			lch_p["purse_dirty"] = pd_l
			lch_p["skip_intent_event"] = use_bucket_cache
			if use_bucket_cache:
				lch_p["cur_ready"] = ready_b_l[0]
				lch_p["active_ms"] = active_ms_l
				lch_p["resolve_buckets"] = resolve_b_l
			else:
				lch_p.erase("cur_ready")
				lch_p.erase("active_ms")
				lch_p.erase("resolve_buckets")
			while p_st < n_lgd:
				var sub_st: PackedStringArray = launch_psa if p_st == 0 else launch_psa.slice(p_st)
				lch_p["pids"] = sub_st
				var n_st: Dictionary = WorldSimBackend.milestone_commit_events_batch(lch_p)
				if n_st.is_empty():
					break
				var seids_ok: PackedStringArray = n_st["event_ids"] as PackedStringArray
				started_n += seids_ok.size()
				if not use_bucket_cache:
					for seid_ok in seids_ok:
						if seid_ok != "":
							out_events.append(seid_ok)
				var fbs_st: PackedStringArray = n_st.get("fallback_pids", PackedStringArray()) as PackedStringArray
				if fbs_st.is_empty():
					idx_l = n_lgd
					break
				var fb_st_pid: String = fbs_st[0]
				var fb_st_idx: int = p_st
				while fb_st_idx < n_lgd and to_launch[fb_st_idx] != fb_st_pid:
					fb_st_idx += 1
				if chosen_launch_kinds.has(fb_st_pid):
					var fb_ck: String = str(chosen_launch_kinds[fb_st_pid])
					if fb_ck != "":
						var st_res_fb: Dictionary = start_milestone(db, fb_st_pid, fb_ck, season_abs, year, s_idx, -1, season_cache, gd)
						if bool(st_res_fb.get("started", false)):
							started_n += 1
							if use_bucket_cache:
								_erase_ready_bucket(ready_b_l, int(tracked_l.get(fb_st_pid, 0)), fb_st_pid)
								var rs_fb: int = int(st_res_fb.get("resolve_season", season_abs + 3))
								active_ms_l[fb_st_pid] = rs_fb
								_schedule_resolve(resolve_b_l, rs_fb, fb_st_pid)
							var seid_fb: String = str(st_res_fb.get("event_id", ""))
							if seid_fb != "":
								out_events.append(seid_fb)
				p_st = fb_st_idx + 1
				idx_l = p_st
			lch_p.clear()
		while idx_l < n_lgd:
			var lpid: String = to_launch[idx_l]
			idx_l += 1
			if not chosen_launch_kinds.has(lpid):
				continue
			var chosen_kind: String = str(chosen_launch_kinds[lpid])
			if chosen_kind == "":
				continue
			var st_res: Dictionary = start_milestone(db, lpid, chosen_kind, season_abs, year, s_idx, -1, season_cache, gd)
			if bool(st_res.get("started", false)):
				started_n += 1
				if use_bucket_cache:
					_erase_ready_bucket(ready_b_l, int(tracked_l.get(lpid, 0)), lpid)
					var rs_l: int = int(st_res.get("resolve_season", season_abs + 3))
					active_ms_l[lpid] = rs_l
					_schedule_resolve(resolve_b_l, rs_l, lpid)
				var seid: String = str(st_res.get("event_id", ""))
				if seid != "":
					out_events.append(seid)

	return {
		"started": started_n,
		"resolved": resolved_n,
		"yielded": yielded_n,
		"event_ids": out_events,
	}


## Starts Beat 1 (`Intent`) of a lightweight 2-beat personal milestone on [param pid].
## Does NOT reset `seasons_since_life_beat` (reset occurs strictly on Beat 2 `Outcome`).
## Emits a lightweight `"milestone_intent"` event carrying the shared `ProseComposer` payload.
static func start_milestone(
	db: WorldDB,
	pid: String,
	kind: String,
	season_abs: int,
	year: int,
	s_idx: int,
	dur_override: int = -1,
	season_cache: Dictionary = {},
	gd: GameData = null
) -> Dictionary:
	if db == null or pid == "":
		return {"started": false, "reason": "invalid_args"}
	var people_tbl: Dictionary = (
		season_cache["_people_tbl"] as Dictionary
		if season_cache.has("_people_tbl")
		else db.table_view("people")
	)
	var pv: Variant = people_tbl.get(pid, null)
	if not (pv is Dictionary):
		return {"started": false, "reason": "missing_person"}
	var p: Dictionary = pv as Dictionary
	if p.get("alive") != true or p.get("is_beast") == true or p.get("is_player") == true:
		return {"started": false, "reason": "ineligible_person"}

	var ms_cfg: Dictionary = (
		season_cache["_ms_cfg"] as Dictionary
		if season_cache.has("_ms_cfg")
		else _milestone_cfg(gd)
	)
	var dur_min: int = int(ms_cfg["dur_min"])
	var dur_max: int = int(ms_cfg["dur_max"])
	var max_dyn_tech: int = int(ms_cfg["max_dynamic_techniques_global"])

	if kind == "":
		return {"started": false, "reason": "all_kinds_capped"}
	var eff_kind: String = kind if kind in ALL_KINDS else KIND_SECLUSION_TRIAL
	var rng: RandomNumberGenerator = (
		season_cache["_rng"] as RandomNumberGenerator
		if season_cache.has("_rng")
		else RandomNumberGenerator.new()
	)
	rng.seed = RngUtils.stable_hash("milestone_intent:" + pid + ":" + str(season_abs) + ":" + eff_kind)

	var dur: int = (
		clampi(dur_override, 1, 12)
		if dur_override > 0
		else (dur_min + (int(rng.randi()) % maxi(1, dur_max - dur_min + 1)))
	)
	var place_id: String = str(p.get("location_id", ""))
	var sect_id: String = str(p.get("sect_id", ""))
	var realm_idx: int = int(p.get("realm_index", 0))
	var actor_name: String = str(p.get("name", pid))
	var target_id: String = ""
	var ruin_id: String = ""
	if eff_kind == KIND_RUIN_PILGRIMAGE or eff_kind == KIND_PILGRIMAGE_HOLY_PEAK:
		var rinfo: Dictionary = _pick_ruin_or_landmark_info(db, p, rng, season_cache)
		target_id = str(rinfo.get("place_id", ""))
		ruin_id = str(rinfo.get("ruin_id", "")) if eff_kind == KIND_RUIN_PILGRIMAGE else ""
	else:
		target_id = _pick_intent_target(db, p, pid, eff_kind, rng, season_cache)
	var barrier_progress: String = ""
	var target_name: String = _entity_name_fast(db, target_id, people_tbl, season_cache)
	var creation_kind: String = ""
	var name_parts: Dictionary = {}
	var lineage_parts: Dictionary = {}
	if eff_kind == KIND_FORGE_ART_OR_RELIC:
		var w_led_ro: Dictionary = (
			season_cache["_w_led"] as Dictionary
			if season_cache.has("_w_led")
			else db.peek_record("world", WorldLedgers.WORLD_ID)
		)
		var dyn_cnt_ro: int = int(w_led_ro.get("dynamic_techniques_count", 0))
		creation_kind = "art" if (dyn_cnt_ro < max_dyn_tech and rng.randf() < 0.55) else "relic"
		name_parts = _build_name_parts(p, creation_kind, rng)
	elif eff_kind == KIND_FOUND_BRANCH_CLAN:
		lineage_parts = _build_lineage_parts(p, pid, _DaoLineages.KIND_BLOOD, rng)
	elif eff_kind == KIND_TAKE_PROTEGE:
		lineage_parts = _build_lineage_parts(p, pid, _DaoLineages.KIND_SU_MON, rng)
	var cost_lt: float = _planned_cost_lt(db, pid, realm_idx, eff_kind)

	var ag_v: Variant = p.get("agent", null)
	var had_ag: bool = ag_v is Dictionary
	var ag: Dictionary = ag_v as Dictionary if had_ag else {"state": "IDLE_CULTIVATING", "tier": 1, "sticky_tier": 2}
	var ms_payload := {
		"kind": eff_kind,
		"stage": 1,
		"started_season": season_abs,
		"resolve_season": season_abs + dur,
		"place_id": place_id,
		"target_id": target_id,
		"cost_lt": cost_lt,
	}
	if ruin_id != "":
		ms_payload["ruin_id"] = ruin_id
	if creation_kind != "":
		ms_payload["creation_kind"] = creation_kind
	if not name_parts.is_empty():
		ms_payload["name_parts"] = name_parts
	if not lineage_parts.is_empty():
		ms_payload["lineage_parts"] = lineage_parts
	ag["milestone"] = ms_payload
	# Explicitly preserve `seasons_since_life_beat` on Intent (reset ONLY on Outcome!).
	if not had_ag:
		db.set_person_agent_raw(pid, ag, false, true)

	var trait_tag: String = _primary_trait(p)
	var mem_kind: String = _NpcMemories.latest_memory_kind(p)
	var ev_places: Array = [place_id] if place_id != "" else []
	var ev_sects: Array = [sect_id] if sect_id != "" else []
	var intent_slots := {
		"kind": eff_kind,
		"trait_tag": trait_tag,
		"realm": realm_idx,
		"actor": actor_name,
	}
	if place_id != "":
		intent_slots["place_id"] = place_id
	if sect_id != "":
		intent_slots["sect_id"] = sect_id
	if mem_kind != "":
		intent_slots["mem_kind"] = mem_kind
	if target_name != "":
		intent_slots["target"] = target_name
	if creation_kind != "":
		intent_slots["creation_kind"] = creation_kind
	if not name_parts.is_empty():
		intent_slots["name_parts"] = name_parts
	if not lineage_parts.is_empty():
		intent_slots["lineage_parts"] = lineage_parts
	if bool(season_cache.get("_skip_intent_event", false)):
		return {
			"started": true,
			"resolve_season": season_abs + dur,
			"event_id": "",
		}
	var ev_data := {
		"person_id": pid,
		"kind": eff_kind,
		"stage": 1,
		"resolve_season": season_abs + dur,
		"prose": {
			"comp_id": "milestone_intent",
			"slots": intent_slots,
		},
	}
	if creation_kind != "":
		ev_data["creation_kind"] = creation_kind
	var eid: String = db.log_event_owned(
		year,
		s_idx,
		"milestone_intent",
		"",
		[pid],
		ev_places,
		[],
		ev_data
	)
	if season_cache.has("_fast_ret"):
		return {
			"started": true,
			"resolve_season": season_abs + dur,
			"event_id": eid,
		}
	return {
		"started": true,
		"kind": eff_kind,
		"creation_kind": creation_kind,
		"name_parts": name_parts.duplicate(false),
		"lineage_parts": lineage_parts.duplicate(false),
		"duration": dur,
		"resolve_season": season_abs + dur,
		"event_id": eid,
	}


## Resolves Beat 2 (`Outcome`) of an active personal milestone on [param pid].
## Executes kind-specific effects (honoring all caps and `MoneyLedger.burn(..., "milestone_forge")`),
## records structured memory via [NpcMemories], resets `seasons_since_life_beat = 0`, marks
## `has_ledger_or_biography_milestone = true`, clears `agent["milestone"]`, and emits a
## `"milestone_outcome"` chronicle event with the shared `ProseComposer` payload.
static func resolve_milestone(
	db: WorldDB,
	pid: String,
	season_abs: int,
	year: int,
	s_idx: int,
	money: Variant = null,
	gd: GameData = null,
	season_cache: Dictionary = {}
) -> Dictionary:
	if db == null or pid == "":
		return {"resolved": false, "reason": "invalid_args"}
	var people_tbl: Dictionary = (
		season_cache["_people_tbl"] as Dictionary
		if season_cache.has("_people_tbl")
		else db.table_view("people")
	)
	var pv: Variant = people_tbl.get(pid, null)
	if not (pv is Dictionary):
		return {"resolved": false, "reason": "missing_person"}
	var p: Dictionary = pv as Dictionary
	if p.get("alive") != true or p.get("is_beast") == true or p.get("is_player") == true:
		return {"resolved": false, "reason": "ineligible_person"}

	var ag_v: Variant = p.get("agent", null)
	if not (ag_v is Dictionary):
		return {"resolved": false, "reason": "no_agent"}
	var ag: Dictionary = ag_v as Dictionary
	var ms_v: Variant = ag.get("milestone", null)
	if not (ms_v is Dictionary) or (ms_v as Dictionary).is_empty():
		return {"resolved": false, "reason": "no_active_milestone"}
	var ms: Dictionary = ms_v as Dictionary

	var ms_cfg: Dictionary = (
		season_cache["_ms_cfg"] as Dictionary
		if season_cache.has("_ms_cfg")
		else _milestone_cfg(gd)
	)
	var max_forged_npc: int = int(ms_cfg["max_forged_per_npc"])
	var max_dyn_tech: int = int(ms_cfg["max_dynamic_techniques_global"])
	var cult_cap: float = float(ms_cfg["cult_bonus_cap"])

	var kind: String = str(ms.get("kind", KIND_SECLUSION_TRIAL))
	var place_id: String = str(ms.get("place_id", p.get("location_id", "")))
	var target_id: String = str(ms.get("target_id", ""))
	var creation_kind: String = str(ms.get("creation_kind", "")).strip_edges().to_lower()
	var name_parts_v: Variant = ms.get("name_parts", null)
	var name_parts: Dictionary = (name_parts_v as Dictionary).duplicate(false) if name_parts_v is Dictionary else {}
	var lin_parts_v: Variant = ms.get("lineage_parts", null)
	var lineage_parts: Dictionary = (lin_parts_v as Dictionary).duplicate(false) if lin_parts_v is Dictionary else {}
	var planned_cost: float = maxf(0.0, float(ms.get("cost_lt", 0.0)))
	var sect_id: String = str(p.get("sect_id", ""))
	var realm_idx: int = int(p.get("realm_index", 0))
	var actor_name: String = str(p.get("name", pid))

	var rng: RandomNumberGenerator = (
		season_cache["_rng"] as RandomNumberGenerator
		if season_cache.has("_rng")
		else RandomNumberGenerator.new()
	)
	rng.seed = RngUtils.stable_hash("milestone_outcome:" + pid + ":" + str(season_abs) + ":" + kind)

	var prev_cult_bonus: float = float(p.get("milestone_cult_bonus", 0.0))
	var burned_lt: float = 0.0
	var delve_lt: float = 0.0
	var mem_kind_recorded: String = ""
	var outcome_tag: String = "seclusion_insight"
	var lineage_id: String = ""
	var forged_item_id: String = ""
	var forged_item_name: String = ""
	var barrier_progress: String = ""
	var target_name: String = _entity_name_fast(db, target_id, people_tbl, season_cache)

	match kind:
		KIND_FORGE_ART_OR_RELIC:
			var forged_cnt: int = int(p.get("milestone_forged_count", 1 if bool(p.get("milestone_forged", false)) else 0))
			if forged_cnt >= max_forged_npc:
				# Per-NPC cap already reached: diversify cleanly instead of repeating seclusion_insight.
				kind = KIND_SECLUSION_TRIAL
				creation_kind = ""
				name_parts = {}
				var bonus_fb: float = minf(cult_cap, float(p.get("milestone_cult_bonus", 0.0)) + 0.02)
				p["milestone_cult_bonus"] = bonus_fb
				var fb_mems_f: Dictionary = _extract_person_mem_counts(p)
				mem_kind_recorded = "seclusion_insight" if not fb_mems_f.has("seclusion_insight") else "prestige_gain"
				outcome_tag = mem_kind_recorded
			else:
				var ledgers: Dictionary = (
					season_cache["_w_led"] as Dictionary
					if season_cache.has("_w_led") and (season_cache["_w_led"] as Dictionary).has("dynamic_techniques_count")
					else WorldLedgers.ensure(db)
				)
				var dyn_cnt: int = int(ledgers.get("dynamic_techniques_count", 0))
				if creation_kind != "art" and creation_kind != "relic":
					creation_kind = "art" if (dyn_cnt < max_dyn_tech and rng.randf() < 0.55) else "relic"
				if creation_kind == "art" and dyn_cnt >= max_dyn_tech:
					creation_kind = "relic"
				if name_parts.is_empty():
					name_parts = _build_name_parts(p, creation_kind, rng)
				else:
					name_parts["k"] = creation_kind
				burned_lt = _burn_milestone_cost(db, pid, planned_cost, money)
				if creation_kind == "art":
					ledgers["dynamic_techniques_count"] = mini(max_dyn_tech, dyn_cnt + 1)
					mem_kind_recorded = "forged_art"
					outcome_tag = "forged_art"
				else:
					mem_kind_recorded = "forged_relic"
					outcome_tag = "forged_relic"
				forged_item_id = "sig_%s_%s_%d" % [creation_kind, pid, forged_cnt + 1]
				forged_item_name = compose_forged_name(name_parts)
				var add_bonus: float = 0.04 + float(mini(4, realm_idx)) * 0.01
				p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + add_bonus, 0.0, cult_cap)
				p["milestone_forged"] = true
				p["milestone_forged_count"] = forged_cnt + 1
				p["milestone_forged_parts"] = name_parts.duplicate(false)
				p["signature_creation_kind"] = creation_kind
				p["signature_forged_item_id"] = forged_item_id
				p["signature_forged_item_name"] = forged_item_name
				var own_lin: String = str(p.get("dao_lineage_id", "")).strip_edges()
				if own_lin != "":
					_DaoLineages.add_renown(db, own_lin, 15.0, false)

		KIND_TAKE_PROTEGE:
			var protege_id: String = target_id
			if protege_id == "" or not _is_valid_protege_candidate(db, pid, p, protege_id):
				protege_id = _find_protege_candidate(db, pid, p, rng, season_cache)
			var sm_res: Dictionary = {"ok": true}
			if protege_id != "":
				target_id = protege_id
				target_name = _entity_name(db, protege_id)
				if gd != null and Ties.enabled(gd):
					sm_res = Ties.set_master(gd, db, protege_id, pid, season_abs)
				else:
					var disc_rec: Dictionary = db.get_record("people", protege_id)
					if not disc_rec.is_empty():
						disc_rec["master_id"] = pid
						db.put("people", disc_rec)
			if protege_id != "" and bool(sm_res.get("ok", false)):
				if lineage_parts.is_empty():
					lineage_parts = _build_lineage_parts(p, pid, _DaoLineages.KIND_SU_MON, rng)
				var sm_lin_id: String = str(p.get("su_mon_lineage_id", "")).strip_edges()
				if sm_lin_id == "":
					var created_sm: Dictionary = _DaoLineages.register_lineage(
						db, pid, _DaoLineages.KIND_SU_MON, "", year, sect_id, 20.0, true, s_idx, lineage_parts
					)
					sm_lin_id = str(created_sm.get("id", ""))
					if created_sm.get("lineage_parts") is Dictionary:
						lineage_parts = (created_sm["lineage_parts"] as Dictionary).duplicate(true)
				if sm_lin_id != "":
					_DaoLineages.enroll_member(db, sm_lin_id, protege_id)
					_DaoLineages.add_renown(db, sm_lin_id, 10.0, false)
					lineage_id = sm_lin_id
				mem_kind_recorded = "took_protege"
				outcome_tag = "took_protege"
			else:
				# No eligible protégé available: resolve honestly as sought_protege (never took_protege!).
				lineage_parts = {}; target_id = ""; target_name = ""
				p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + 0.02, 0.0, cult_cap)
				mem_kind_recorded = "sought_protege"
				outcome_tag = "sought_protege"

		KIND_USURP_ELDER:
			var cur_rank: String = str(p.get("sect_rank", "")).strip_edges().to_lower()
			var next_rank: String = str(_ELDER_USURP_PROMOTION.get(cur_rank, ""))
			if (
				sect_id != ""
				and next_rank != ""
				and not _is_already_elder_or_higher(cur_rank)
				and not _has_claimed_elder_in_sect(p, sect_id)
			):
				var rival_id: String = target_id
				if rival_id == "" or not _is_valid_elder_rival(db, pid, sect_id, rival_id):
					rival_id = _find_elder_rival(db, pid, sect_id, rng, season_cache)
				target_id = rival_id
				target_name = _entity_name(db, rival_id)
				var my_pow: float = maxf(1.0, float(p.get("power", float(realm_idx + 1) * 100.0)))
				var riv_pow: float = my_pow
				if rival_id != "":
					var rv: Dictionary = people_tbl.get(rival_id, {}) as Dictionary
					riv_pow = maxf(1.0, float(rv.get("power", float(int(rv.get("realm_index", 1)) + 1) * 100.0)))
				var win_p: float = clampf(my_pow / (my_pow + riv_pow) + 0.10, 0.20, 0.85)
				if rng.randf() < win_p:
					p["sect_rank"] = next_rank
					p["last_sect_rank"] = next_rank
					if p.has("authored_rank"):
						p["authored_rank"] = ""
					_record_elder_seat_claimed(ag, sect_id)
					db.mark_s2_dirty(pid)
					if rival_id != "" and next_rank == "truong_lao":
						var riv_v: Variant = people_tbl.get(rival_id, null)
						if typeof(riv_v) == TYPE_DICTIONARY and str((riv_v as Dictionary).get("sect_rank", "")) == "truong_lao":
							var riv_d: Dictionary = riv_v as Dictionary
							riv_d["sect_rank"] = "chap_su"
							riv_d["last_sect_rank"] = "chap_su"
							if riv_d.has("authored_rank"):
								riv_d["authored_rank"] = ""
							if _NpcMemories.is_life_ledger_eligible(riv_d):
								_NpcMemories.append_life_ledger_on_record(riv_d, {
									"y": year, "sn": s_idx, "kind": "sect_elder",
									"other_id": pid, "other_name": str(p.get("name", pid)),
									"place_id": str(riv_d.get("location_id", "")), "sect_id": sect_id,
									"item_name": "", "detail": "demoted:chap_su",
									"ev_id": "dem:%s:%d" % [rival_id, season_abs],
								})
							db.mark_s2_dirty(rival_id)
					mem_kind_recorded = "usurped_elder"
					outcome_tag = "usurped_elder"
				else:
					mem_kind_recorded = "duel_defeat"
					outcome_tag = "repelled"
					_NpcMemories.maybe_evolve_trait(db, pid, "duel_defeat", season_abs, gd, year, s_idx)
			else:
				mem_kind_recorded = "prestige_gain"
				outcome_tag = "prestige_gain"
				p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + 0.02, 0.0, cult_cap)

		KIND_FOUND_BRANCH_CLAN:
			if bool(p.get("milestone_founded_clan", false)):
				# Per-NPC cap <= 1 already reached: diversify cleanly instead of repeating seclusion_insight.
				kind = KIND_SECLUSION_TRIAL
				lineage_parts = {}
				p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + 0.02, 0.0, cult_cap)
				var fb_mems_c: Dictionary = _extract_person_mem_counts(p)
				mem_kind_recorded = "seclusion_insight" if not fb_mems_c.has("seclusion_insight") else "prestige_gain"
				outcome_tag = mem_kind_recorded
			else:
				burned_lt = _burn_milestone_cost(db, pid, planned_cost, money)
				if lineage_parts.is_empty():
					lineage_parts = _build_lineage_parts(p, pid, _DaoLineages.KIND_BLOOD, rng)
				var clan_res: Dictionary = _DaoLineages.register_lineage(
					db, pid, _DaoLineages.KIND_BLOOD, "", year, sect_id, 25.0, true, s_idx, lineage_parts
				)
				lineage_id = str(clan_res.get("id", ""))
				if clan_res.get("lineage_parts") is Dictionary:
					lineage_parts = (clan_res["lineage_parts"] as Dictionary).duplicate(true)
				if lineage_id != "":
					p["milestone_founded_clan"] = true
					mem_kind_recorded = "founded_clan"
					outcome_tag = "founded_clan"
				else:
					lineage_parts = {}
					p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + 0.02, 0.0, cult_cap)
					mem_kind_recorded = "prestige_gain"
					outcome_tag = "prestige_gain"

		KIND_SECLUSION_TRIAL:
			if rng.randf() < 0.72:
				p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + 0.03, 0.0, cult_cap)
				# Grant real cultivation progress (`tu_vi`) and check whether a genuine stage advance occurred (`#3b(e)`).
				var tv_gain: float = 25.0 * pow(2.5, float(mini(4, realm_idx)))
				var new_tv: float = float(p.get("tu_vi", 0.0)) + tv_gain
				p["tu_vi"] = new_tv
				var cur_st: int = int(p.get("stage", 0))
				var advanced_stage: bool = false
				if cur_st < 2 and gd != null:
					var r_def: Dictionary = gd.realm(realm_idx)
					var st_req: float = float(r_def.get("tu_vi_per_stage", r_def.get("stage_tu_vi", 0.0)))
					if st_req > 0.0 and new_tv >= st_req * float(cur_st + 1):
						p["stage"] = cur_st + 1
						advanced_stage = true
				db.mark_s2_dirty(pid)
				barrier_progress = "stage_advance" if advanced_stage else "partial_insight"
				var _sm_res: Array = _AgencyGuards.resolve_seclusion_mem_kind(_is_special_cast_person(p), _extract_person_mem_counts(p))
				mem_kind_recorded = str(_sm_res[0]); outcome_tag = str(_sm_res[1])
				_NpcMemories.maybe_evolve_trait(db, pid, "seclusion_trial", season_abs, gd, year, s_idx)
			else:
				mem_kind_recorded = "tribulation_scar"
				outcome_tag = "scarred"
				_NpcMemories.maybe_evolve_trait(db, pid, "tribulation_scar", season_abs, gd, year, s_idx)

		KIND_RUIN_PILGRIMAGE:
			# Strictly conserved delve against real `w_world_ledgers["ruins"]` (zero cash minted!) + bounded bonus.
			p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + 0.025, 0.0, cult_cap)
			var ms_ruin_id: String = str(ms.get("ruin_id", "")).strip_edges()
			var ruin_target: String = (
				ms_ruin_id if ms_ruin_id != "" else (target_id if target_id != "" else place_id)
			)
			var may_have_ruins: bool = bool(season_cache.get("_has_ruins", true))
			if may_have_ruins and ruin_target != "" and money != null:
				var delve_res: Dictionary = _DynamicAges.resolve_ruin_delve(
					db, ruin_target, pid, money, season_abs, gd
				)
				if bool(delve_res.get("ok", false)):
					delve_lt = float(delve_res.get("total_paid", 0.0))
			mem_kind_recorded = "ruin_pilgrimage"
			outcome_tag = "ruin_pilgrimage"

		KIND_AVENGE_FALLEN_KIN:
			var cul_id_a: String = target_id.strip_edges()
			var has_cul_a: bool = cul_id_a != "" and cul_id_a != pid and people_tbl.has(cul_id_a)
			if not has_cul_a:
				cul_id_a = _find_avenge_culprit(db, p, pid)
				has_cul_a = cul_id_a != "" and people_tbl.has(cul_id_a)
			if has_cul_a:
				target_id = cul_id_a
				target_name = _entity_name(db, cul_id_a)
				var my_pow_a: float = maxf(1.0, float(p.get("power", float(realm_idx + 1) * 100.0)))
				var tgt_pow_a: float = my_pow_a
				var cul_rv: Variant = people_tbl.get(cul_id_a, null)
				if cul_rv is Dictionary:
					var cul_d: Dictionary = cul_rv as Dictionary
					tgt_pow_a = maxf(1.0, float(cul_d.get("power", float(int(cul_d.get("realm_index", 1)) + 1) * 100.0)))
				var win_p_a: float = clampf(my_pow_a / (my_pow_a + tgt_pow_a) + 0.12, 0.25, 0.85)
				if rng.randf() < win_p_a:
					p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + 0.025, 0.0, cult_cap)
					mem_kind_recorded = "duel_win"
					outcome_tag = "avenge_fallen_kin"
					_NpcMemories.maybe_evolve_trait(db, pid, "duel_win", season_abs, gd, year, s_idx)
				else:
					mem_kind_recorded = "duel_defeat"
					outcome_tag = "repelled"
					_NpcMemories.maybe_evolve_trait(db, pid, "duel_defeat", season_abs, gd, year, s_idx)
			else:
				target_id = ""
				target_name = ""
				mem_kind_recorded = "duel_defeat"
				outcome_tag = "repelled"
				_NpcMemories.maybe_evolve_trait(db, pid, "duel_defeat", season_abs, gd, year, s_idx)

		KIND_CLAIM_SECT_ELDER_SEAT:
			var cur_rank_c: String = str(p.get("sect_rank", "")).strip_edges().to_lower()
			var next_rank_c: String = str(_ELDER_USURP_PROMOTION.get(cur_rank_c, ""))
			if (
				sect_id != ""
				and next_rank_c != ""
				and not _is_already_elder_or_higher(cur_rank_c)
				and not _has_claimed_elder_in_sect(p, sect_id)
			):
				var rival_id_c: String = target_id
				if rival_id_c == "" or not _is_valid_elder_rival(db, pid, sect_id, rival_id_c):
					rival_id_c = _find_elder_rival(db, pid, sect_id, rng, season_cache)
				target_id = rival_id_c
				target_name = _entity_name(db, rival_id_c)
				var my_pow_c: float = maxf(1.0, float(p.get("power", float(realm_idx + 1) * 100.0)))
				var riv_pow_c: float = my_pow_c
				if rival_id_c != "":
					var rv_c: Dictionary = people_tbl.get(rival_id_c, {}) as Dictionary
					riv_pow_c = maxf(1.0, float(rv_c.get("power", float(int(rv_c.get("realm_index", 1)) + 1) * 100.0)))
				var win_p_c: float = clampf(my_pow_c / (my_pow_c + riv_pow_c) + 0.14, 0.25, 0.88)
				if rng.randf() < win_p_c:
					p["sect_rank"] = next_rank_c
					p["last_sect_rank"] = next_rank_c
					if p.has("authored_rank"):
						p["authored_rank"] = ""
					_record_elder_seat_claimed(ag, sect_id)
					db.mark_s2_dirty(pid)
					if rival_id_c != "" and next_rank_c == "truong_lao":
						var riv_vc: Variant = people_tbl.get(rival_id_c, null)
						if typeof(riv_vc) == TYPE_DICTIONARY and str((riv_vc as Dictionary).get("sect_rank", "")) == "truong_lao":
							var riv_dc: Dictionary = riv_vc as Dictionary
							riv_dc["sect_rank"] = "chap_su"
							riv_dc["last_sect_rank"] = "chap_su"
							if riv_dc.has("authored_rank"):
								riv_dc["authored_rank"] = ""
							if _NpcMemories.is_life_ledger_eligible(riv_dc):
								_NpcMemories.append_life_ledger_on_record(riv_dc, {
									"y": year, "sn": s_idx, "kind": "sect_elder",
									"other_id": pid, "other_name": str(p.get("name", pid)),
									"place_id": str(riv_dc.get("location_id", "")), "sect_id": sect_id,
									"item_name": "", "detail": "demoted:chap_su",
									"ev_id": "dem:%s:%d" % [rival_id_c, season_abs],
								})
							db.mark_s2_dirty(rival_id_c)
					mem_kind_recorded = "usurped_elder"
					outcome_tag = "usurped_elder"
				else:
					p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + 0.02, 0.0, cult_cap)
					mem_kind_recorded = "prestige_gain"
					outcome_tag = "prestige_gain"
			else:
				mem_kind_recorded = "prestige_gain"
				outcome_tag = "prestige_gain"
				p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + 0.02, 0.0, cult_cap)

		KIND_ALCHEMY_GRAND_CONCOCTION:
			burned_lt = _burn_milestone_cost(db, pid, planned_cost, money)
			if rng.randf() < 0.78:
				p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + 0.035, 0.0, cult_cap)
				mem_kind_recorded = "alchemy_mastery"
				outcome_tag = "alchemy_grand_concoction"
			else:
				mem_kind_recorded = "tribulation_scar"
				outcome_tag = "scarred"
				_NpcMemories.maybe_evolve_trait(db, pid, "tribulation_scar", season_abs, gd, year, s_idx)

		KIND_PILGRIMAGE_HOLY_PEAK:
			if rng.randf() < 0.80:
				p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + 0.03, 0.0, cult_cap)
				mem_kind_recorded = "holy_pilgrimage"
				outcome_tag = "pilgrimage_holy_peak"
				_NpcMemories.maybe_evolve_trait(db, pid, "seclusion_trial", season_abs, gd, year, s_idx)
			else:
				mem_kind_recorded = "tribulation_scar"
				outcome_tag = "scarred"
				_NpcMemories.maybe_evolve_trait(db, pid, "tribulation_scar", season_abs, gd, year, s_idx)

		_:
			var _sm_def: Array = _AgencyGuards.resolve_seclusion_mem_kind(_is_special_cast_person(p), _extract_person_mem_counts(p))
			mem_kind_recorded = str(_sm_def[0]); outcome_tag = str(_sm_def[1])

	# Sync PeopleSoA in O(1) if milestone_cult_bonus changed (avoiding full 20-column slot re-extraction!).
	var new_cult_bonus: float = float(p.get("milestone_cult_bonus", 0.0))
	if not is_equal_approx(new_cult_bonus, prev_cult_bonus):
		var delta_cult_pct: float = (clampf(new_cult_bonus, 0.0, 0.08) - clampf(prev_cult_bonus, 0.0, 0.08)) * 100.0
		if delta_cult_pct != 0.0:
			db.add_s2_tie_cult_pct(pid, delta_cult_pct)
	var ag_cur_v: Variant = p.get("agent", null)
	var ag_final: Dictionary = ag_cur_v as Dictionary if ag_cur_v is Dictionary else ag
	ag_final.erase("milestone")
	ag_final["seasons_since_life_beat"] = 0
	ag_final["lull_anchor_season"] = season_abs
	note_dirty_anchor_pid(db, pid)
	ag_final["last_notable_season"] = season_abs
	var mc_v: Variant = ag_final.get("milestone_counts", null)
	var mc_d: Dictionary = mc_v as Dictionary if mc_v is Dictionary else {}
	mc_d[kind] = int(mc_d.get(kind, 0)) + 1
	ag_final["milestone_counts"] = mc_d
	if ag_cur_v is Dictionary:
		p["has_ledger_or_biography_milestone"] = true
	else:
		db.set_person_agent_raw(pid, ag_final, true, false)

	var trait_tag: String = _primary_trait(p)
	var ev_places: Array = [place_id] if place_id != "" else []
	var ev_sects: Array = [sect_id] if sect_id != "" else []
	var ev_people: Array = [pid]
	if target_id != "" and target_id != pid and people_tbl.has(target_id):
		ev_people.append(target_id)

	var out_slots := {
		"kind": kind,
		"outcome": outcome_tag,
		"trait_tag": trait_tag,
		"realm": realm_idx,
		"actor": actor_name,
	}
	if place_id != "":
		out_slots["place_id"] = place_id
	if sect_id != "":
		out_slots["sect_id"] = sect_id
	if mem_kind_recorded != "":
		out_slots["mem_kind"] = mem_kind_recorded
	if target_name != "":
		out_slots["target"] = target_name
	if creation_kind != "":
		out_slots["creation_kind"] = creation_kind
	if barrier_progress != "":
		out_slots["barrier_progress"] = barrier_progress
	if not name_parts.is_empty():
		out_slots["name_parts"] = name_parts
	if not lineage_parts.is_empty():
		out_slots["lineage_parts"] = lineage_parts
	var ev_data := {
		"person_id": pid,
		"kind": kind,
		"stage": 2,
		"outcome": outcome_tag,
		"prose": {
			"comp_id": "milestone_outcome",
			"slots": out_slots,
		},
	}
	if creation_kind != "":
		ev_data["creation_kind"] = creation_kind
	if not name_parts.is_empty():
		ev_data["name_parts"] = name_parts
	if not lineage_parts.is_empty():
		ev_data["lineage_parts"] = lineage_parts
	if burned_lt > 0.0:
		ev_data["cost_lt"] = burned_lt
	if delve_lt > 0.0:
		ev_data["delve_lt"] = delve_lt
	if lineage_id != "":
		ev_data["lineage_id"] = lineage_id
	if forged_item_id != "":
		ev_data["item_id"] = forged_item_id
	if forged_item_name != "":
		ev_data["item_name"] = forged_item_name
	var eid: String = db.log_event_owned(
		year,
		s_idx,
		"milestone_outcome",
		"",
		ev_people,
		ev_places,
		[],
		ev_data
	)

	if mem_kind_recorded != "":
		var mem_params: Dictionary = {}
		if target_id != "" and target_id != pid and people_tbl.has(target_id):
			mem_params["other_id"] = target_id
			if target_name != "":
				mem_params["other_name"] = target_name
		if target_name != "":
			mem_params["target"] = target_name
		if not name_parts.is_empty():
			mem_params["name_parts"] = name_parts
		if not lineage_parts.is_empty():
			mem_params["lineage_parts"] = lineage_parts
		if forged_item_id != "":
			mem_params["item_id"] = forged_item_id
		if forged_item_name != "":
			mem_params["item_name"] = forged_item_name
			mem_params["item"] = forged_item_name
		if mem_kind_recorded == "usurped_elder" and sect_id != "":
			mem_params["sect_id"] = sect_id
		if kind in [KIND_AVENGE_FALLEN_KIN, KIND_ALCHEMY_GRAND_CONCOCTION, KIND_PILGRIMAGE_HOLY_PEAK]:
			mem_params["milestone_kind"] = kind
		_NpcMemories.record_memory(
			db,
			pid,
			mem_kind_recorded,
			eid,
			"mem." + mem_kind_recorded,
			mem_params,
			year,
			s_idx
		)
	# Ensure defining milestone climaxes whose memory kind doesn't auto-mirror (e.g. avenge_fallen_kin duel_win)
	# still record a compact life_ledger entry on Cast/Tier-0/1 characters.
	if kind == KIND_AVENGE_FALLEN_KIN and outcome_tag == "avenge_fallen_kin" and _NpcMemories.is_life_ledger_eligible(p):
		_NpcMemories.append_life_ledger_on_record(p, {
			"y": year,
			"sn": s_idx,
			"kind": "milestone_climax",
			"other_id": target_id if people_tbl.has(target_id) else "",
			"other_name": target_name if people_tbl.has(target_id) else "",
			"place_id": place_id,
			"sect_id": sect_id,
			"item_name": "",
			"detail": KIND_AVENGE_FALLEN_KIN,
			"ev_id": eid,
		})

	if season_cache.has("_fast_ret"):
		return {
			"resolved": true,
			"event_id": eid,
			"lineage_id": lineage_id,
			"outcome": outcome_tag,
			"target_id": target_id,
		}
	return {
		"resolved": true,
		"kind": kind,
		"outcome": outcome_tag,
		"creation_kind": creation_kind,
		"name_parts": name_parts.duplicate(false),
		"lineage_parts": lineage_parts.duplicate(false),
		"burned_lt": burned_lt,
		"memory_kind": mem_kind_recorded,
		"lineage_id": lineage_id,
		"event_id": eid,
	}


# --- Internal Selection, Conservation & Target Helpers --------------------------------------------


## Fires a watchlist-blind (`ADR-0002`), 1-season relational lull-breaker beat (`cast_life` event +
## permanent `life_ledger` entry) for quiet Special Cast cultivator [param pid] without colliding
## with any active `arc_id` or `milestone`, prioritizing real ties (disciple -> rival/feud ->
## spouse/sworn-kin -> sect peer). Returns `{"fired": bool, "event_id": String, "rel_kind": String, "partner_id": String}`.
static func _fire_relational_lull_beat(
	db: WorldDB,
	p: Dictionary,
	pid: String,
	season_abs: int,
	year: int,
	s_idx: int,
	people_tbl: Dictionary,
	sects_tbl: Dictionary,
	rng: RandomNumberGenerator,
	allow_solo_arc_fallback: bool,
	pre_rel_kind: String = "",
	pre_partner_id: String = ""
) -> Dictionary:
	var partner_id: String = pre_partner_id
	var rel_kind: String = pre_rel_kind
	if rel_kind == "":
		var discs: Array[String] = []
		var rivals: Array[String] = []
		var close_kin: Array[String] = []
		var seen_p: Dictionary = {pid: true}
		for raw_t in db.ties_of_any(pid):
			if not (raw_t is Dictionary):
				continue
			var t: Dictionary = raw_t as Dictionary
			var ta: String = str(t.get("a", ""))
			var tb: String = str(t.get("b", ""))
			var oid: String = tb if ta == pid else (ta if tb == pid else "")
			if oid == "" or seen_p.has(oid):
				continue
			var ov: Variant = people_tbl.get(oid, null)
			if not (ov is Dictionary):
				continue
			var o: Dictionary = ov as Dictionary
			if o.get("alive") != true or o.get("is_beast") == true or o.get("is_player") == true:
				continue
			seen_p[oid] = true
			var pin_v: Variant = t.get("pin", null)
			var pin: Dictionary = pin_v as Dictionary if pin_v is Dictionary else {}
			if str(pin.get("su_do", "")) == pid:
				discs.append(oid)
				continue
			var feud_v: Variant = t.get("feud", null)
			var soft_v: Variant = t.get("soft", null)
			var sk: String = str((soft_v as Dictionary).get("kind", "")) if soft_v is Dictionary else ""
			if (feud_v is Dictionary and not (feud_v as Dictionary).is_empty()) or sk == "rival" or sk == "enmity":
				rivals.append(oid)
				continue
			if pin.get("dao_lu") == true or pin.get("ket_nghia") == true or pin.get("kin") == true or sk == "friend":
				close_kin.append(oid)

		rng.seed = RngUtils.stable_hash("rel_lull_pick:" + pid + ":" + str(season_abs))
		var _rk_want: String = _AgencyGuards.pick_rel_lull_kind(p, not discs.is_empty(), not rivals.is_empty(), not close_kin.is_empty(), false)
		if _rk_want == "disciple_guidance":
			discs.sort()
			partner_id = discs[rng.randi_range(0, discs.size() - 1)]
			rel_kind = "disciple_guidance"
		elif _rk_want == "rival_clash":
			rivals.sort()
			partner_id = rivals[rng.randi_range(0, rivals.size() - 1)]
			rel_kind = "rival_clash"
		elif _rk_want == "kin_moment":
			close_kin.sort()
			partner_id = close_kin[rng.randi_range(0, close_kin.size() - 1)]
			rel_kind = "kin_moment"
		else:
			var sid_p: String = str(p.get("sect_id", "")).strip_edges()
			if sid_p != "" and sects_tbl.has(sid_p):
				if not db.is_inheritance_index_ready():
					db.inheritance_index()
				var peers_v: Variant = db.inheritance_by_sect_view().get(sid_p, null)
				if peers_v is Array:
					# Order-independent min-hash across all living sect peers (100% live-vs-cold-reload bit-identical!).
					var pick_salt: int = rng.randi()
					var best_prid: String = ""
					var best_h: int = 0x7FFFFFFF
					for raw_pr in peers_v as Array:
						if not (raw_pr is Dictionary):
							continue
						var pr: Dictionary = raw_pr as Dictionary
						var prid: String = str(pr.get("id", ""))
						if prid == "" or prid == pid or pr.get("alive") != true or pr.get("is_beast") == true or pr.get("is_player") == true:
							continue
						var h_pr: int = RngUtils.stable_hash_continue(pick_salt, prid) & 0x7FFFFFFF
						if best_prid == "" or h_pr < best_h or (h_pr == best_h and prid < best_prid):
							best_h = h_pr
							best_prid = prid
					if best_prid != "":
						partner_id = best_prid
						rel_kind = "sect_drama"

		if partner_id == "":
			if not allow_solo_arc_fallback:
				return {"fired": false}
			rel_kind = "sect_drama"

	var actor_name: String = str(p.get("name", pid))
	var place_id: String = str(p.get("location_id", ""))
	var sect_id: String = str(p.get("sect_id", ""))
	var realm_idx: int = int(p.get("realm_index", 0))
	var trait_tag: String = _primary_trait(p)
	var partner_name: String = ""
	var ev_people: Array = [pid]
	if partner_id != "" and people_tbl.has(partner_id):
		var partner_rec: Dictionary = people_tbl[partner_id] as Dictionary
		partner_name = str(partner_rec.get("name", partner_id))
		ev_people.append(partner_id)
		if rel_kind == "disciple_guidance":
			var d_r: int = int(partner_rec.get("realm_index", 0))
			partner_rec["tu_vi"] = float(partner_rec.get("tu_vi", 0.0)) + 20.0 * pow(2.2, float(mini(4, d_r)))
			db.mark_s2_dirty(partner_id)

	var comp_id: String = "coloc_duel" if rel_kind == "rival_clash" else ("coloc_bond" if partner_name != "" else "milestone_outcome")
	var slots: Dictionary = {
		"actor": actor_name,
		"realm": realm_idx,
		"trait_tag": trait_tag,
		"rel_lull_kind": rel_kind,
	}
	if partner_name != "":
		slots["target"] = partner_name
	if place_id != "":
		slots["place_id"] = place_id
	if sect_id != "":
		slots["sect_id"] = sect_id
	if comp_id == "coloc_duel":
		slots["outcome"] = "victory"
		slots["cause_kind"] = "rivalry"
		slots["cause_key"] = "rivalry"
	elif comp_id == "coloc_bond":
		# Strictly `"friend"` / `"reconcile"` — NEVER `"dao_lu"` or `"sworn"` so zero duplicate ties!
		slots["outcome"] = "reconcile" if rel_kind == "sect_drama" else "friend"
		slots["renewed_bond"] = true
	else:
		slots["kind"] = KIND_SECLUSION_TRIAL
		slots["outcome"] = "prestige_gain"

	var ev_data := {
		"person_id": pid,
		"rel_lull_kind": rel_kind,
		"renewed_bond": true,
		"prose": {"comp_id": comp_id, "slots": slots},
	}
	if partner_id != "":
		ev_data["target_id"] = partner_id
	var eid: String = db.log_event_owned(
		year, s_idx, "cast_life", "", ev_people,
		[place_id] if place_id != "" else [], [sect_id] if sect_id != "" else [], ev_data
	)
	var ag_v: Variant = p.get("agent", null)
	if ag_v is Dictionary:
		var ag_d: Dictionary = ag_v as Dictionary
		ag_d["seasons_since_life_beat"] = 0
		ag_d["lull_anchor_season"] = season_abs
		ag_d["last_notable_season"] = season_abs
		p["has_ledger_or_biography_milestone"] = true
	else:
		db.set_person_agent_raw(pid, {
			"state": "IDLE_CULTIVATING", "tier": 0, "sticky_tier": 2,
			"seasons_since_life_beat": 0, "lull_anchor_season": season_abs, "last_notable_season": season_abs,
		}, true, false)
	note_dirty_anchor_pid(db, pid)
	if _NpcMemories.is_life_ledger_eligible(p):
		_NpcMemories.append_life_ledger_on_record(p, {
			"y": year,
			"sn": s_idx,
			"kind": "milestone_climax",
			"other_id": partner_id,
			"other_name": partner_name,
			"place_id": place_id,
			"sect_id": sect_id,
			"item_name": "",
			"detail": rel_kind,
			"ev_id": eid,
		})
	# Record matching genuine memory (with `skip_ledger: true` since `milestone_climax` is already logged)
	# so relational lull-breakers contribute real diversity without mislabeling unrelated kinds.
	var rel_mem_kind: String = ""
	if rel_kind == "rival_clash":
		rel_mem_kind = "duel_win"
	elif rel_kind == "disciple_guidance":
		rel_mem_kind = "took_protege"
	elif rel_kind == "kin_moment":
		rel_mem_kind = "kin_fellowship"
	elif rel_kind == "sect_drama":
		rel_mem_kind = "prestige_gain"
	if rel_mem_kind != "":
		var rel_mp: Dictionary = {"skip_ledger": true}
		if partner_id != "" and partner_id != pid and people_tbl.has(partner_id):
			rel_mp["other_id"] = partner_id
			if partner_name != "":
				rel_mp["other_name"] = partner_name
				rel_mp["target"] = partner_name
		_NpcMemories.record_memory(db, pid, rel_mem_kind, eid, "mem." + rel_mem_kind, rel_mp, year, s_idx)
	return {"fired": true, "event_id": eid, "rel_kind": rel_kind, "partner_id": partner_id}


static func _storyteller_arc_tempo_mult(db: WorldDB) -> float:
	var rules_v: Variant = db.table_view("world").get("w_storyteller_rules", null)
	if rules_v is Dictionary:
		return clampf(float((rules_v as Dictionary).get("arc_tempo_mult", 1.0)), 0.5, 2.5)
	return 1.0


static func _burn_milestone_cost(db: WorldDB, pid: String, nominal_cost: float, money: Variant) -> float:
	if db == null or pid == "" or not is_finite(nominal_cost) or nominal_cost <= 0.0:
		return 0.0
	var avail: float = maxf(0.0, db.peek_purse(pid))
	var cost: float = floorf(minf(nominal_cost, avail * 0.5))
	if cost <= 0.0:
		return 0.0
	var ledger: MoneyLedger = null
	if money is MoneyLedger:
		ledger = money as MoneyLedger
	elif db.count(WorldEconomy.TABLE) > 0 or db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS):
		ledger = MoneyLedger.new(db)
	if ledger == null:
		return 0.0
	return ledger.burn("npc:" + pid, cost, "milestone_forge")


static func _planned_cost_lt(db: WorldDB, pid: String, realm_idx: int, kind: String) -> float:
	if kind != KIND_FORGE_ART_OR_RELIC and kind != KIND_FOUND_BRANCH_CLAN and kind != KIND_ALCHEMY_GRAND_CONCOCTION:
		return 0.0
	var nominal: float
	var share_cap: float = 0.5
	if kind == KIND_FORGE_ART_OR_RELIC:
		nominal = 120.0 + 180.0 * float(maxi(0, realm_idx))
	elif kind == KIND_ALCHEMY_GRAND_CONCOCTION:
		nominal = 80.0 + 100.0 * float(maxi(0, realm_idx))
		share_cap = 0.35
	else:
		nominal = 200.0 + 150.0 * float(maxi(0, realm_idx))
	var avail: float = maxf(0.0, db.peek_purse(pid))
	return floorf(minf(nominal, avail * share_cap))


static func _extract_person_trait_set(p: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var nt_v: Variant = p.get("npc_traits", null)
	if nt_v is Dictionary:
		for raw_list in (nt_v as Dictionary).values():
			if raw_list is Array:
				for raw_t in raw_list as Array:
					var tid: String = str((raw_t as Dictionary).get("id", "")) if raw_t is Dictionary else str(raw_t)
					tid = tid.strip_edges().to_lower()
					if tid != "":
						out[tid] = true
			elif raw_list is Dictionary:
				var tid_d: String = str((raw_list as Dictionary).get("id", "")).strip_edges().to_lower()
				if tid_d != "":
					out[tid_d] = true
	elif nt_v is Array:
		for raw_t2 in nt_v as Array:
			var tid2: String = str((raw_t2 as Dictionary).get("id", "")) if raw_t2 is Dictionary else str(raw_t2)
			tid2 = tid2.strip_edges().to_lower()
			if tid2 != "":
				out[tid2] = true
	var tr_v: Variant = p.get("traits", null)
	if tr_v is Array:
		for raw_t3 in tr_v as Array:
			var tid3: String = str((raw_t3 as Dictionary).get("id", "")) if raw_t3 is Dictionary else str(raw_t3)
			tid3 = tid3.strip_edges().to_lower()
			if tid3 != "":
				out[tid3] = true
	return out


static func _extract_person_mem_counts(p: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var mems_v: Variant = p.get("memories", null)
	if not (mems_v is Array):
		return out
	for raw_m in mems_v as Array:
		if raw_m is Dictionary:
			var mk: String = str((raw_m as Dictionary).get("kind", "")).strip_edges().to_lower()
			if mk != "":
				var cur: int = int(out.get(mk, 0))
				if cur < 2:
					out[mk] = cur + 1
	return out


static func _pick_milestone_kind(
	db: WorldDB,
	p: Dictionary,
	pid: String,
	season_abs: int,
	max_forged_npc: int = MAX_FORGED_PER_NPC,
	gd: GameData = null,
	ruin_pilg_mult: float = -1.0,
	rng_in: RandomNumberGenerator = null
) -> String:
	var rng: RandomNumberGenerator = rng_in if rng_in != null else RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash("milestone_kind:" + pid + ":" + str(season_abs))
	var ms_cfg: Dictionary = _milestone_cfg(gd)
	var kinds_cfg: Array = ms_cfg.get("milestone_kinds", []) as Array
	if kinds_cfg.is_empty():
		return KIND_SECLUSION_TRIAL

	var realm_idx: int = int(p.get("realm_index", 0))
	var sect_id: String = str(p.get("sect_id", "")).strip_edges()
	var sect_rank: String = str(p.get("sect_rank", "")).strip_edges().to_lower()
	var forged_cnt: int = int(p.get("milestone_forged_count", 1 if bool(p.get("milestone_forged", false)) else 0))
	var can_forge: bool = forged_cnt < max_forged_npc
	var can_clan: bool = not bool(p.get("milestone_founded_clan", false))
	var can_usurp: bool = (
		sect_id != ""
		and _ELDER_USURP_PROMOTION.has(sect_rank)
		and not _is_already_elder_or_higher(sect_rank)
		and not _has_claimed_elder_in_sect(p, sect_id)
	)
	var can_avenge: bool = _find_avenge_culprit(db, p, pid) != ""
	var r_mult: float = ruin_pilg_mult if ruin_pilg_mult >= 0.0 else _DynamicAges.active_modifier(db, "ruin_pilgrimage_mult", gd)

	var trait_set: Dictionary = _extract_person_trait_set(p)
	var mem_counts: Dictionary = _extract_person_mem_counts(p)
	var has_traits: bool = not trait_set.is_empty()
	var has_mems: bool = not mem_counts.is_empty()
	var ms_counts: Dictionary = {}
	var ag_mc_v: Variant = p.get("agent", null)
	if ag_mc_v is Dictionary and (ag_mc_v as Dictionary).get("milestone_counts", null) is Dictionary:
		ms_counts = (ag_mc_v as Dictionary)["milestone_counts"] as Dictionary
	elif p.get("milestone_counts", null) is Dictionary:
		ms_counts = p["milestone_counts"] as Dictionary
	var has_ms_counts: bool = not ms_counts.is_empty()
	var def_repeat_decay: float = float(ms_cfg.get("repeat_decay", DEFAULT_REPEAT_DECAY))
	var def_max_per_kind: int = int(ms_cfg.get("max_per_kind", DEFAULT_MAX_PER_KIND))
	var is_sc_pick: bool = _is_special_cast_person(p)
	var quiet_sc_pick: int = _cast_quiet_seasons(p, season_abs) if is_sc_pick else 0
	var needs_diversity_boost: bool = is_sc_pick and mem_counts.size() < 7
	var strict_unseen_only: bool = is_sc_pick and mem_counts.size() < 6
	var seen_flags := PackedByteArray()
	var has_unseen_eligible: bool = false
	var n_k: int = kinds_cfg.size()
	seen_flags.resize(n_k)
	var weights := PackedFloat64Array()
	weights.resize(n_k)
	var total_w: float = 0.0
	var last_valid_id: String = ""
	for i in n_k:
		var kd_v: Variant = kinds_cfg[i]
		if not (kd_v is Dictionary):
			weights[i] = 0.0
			continue
		var kd: Dictionary = kd_v as Dictionary
		var kid: String = str(kd.get("id", ""))
		var min_r: int = int(kd.get("min_realm", 0))
		if kid == "" or realm_idx < min_r:
			weights[i] = 0.0
			continue
		var done_cnt: int = 0
		if has_ms_counts:
			if kid == KIND_USURP_ELDER or kid == KIND_CLAIM_SECT_ELDER_SEAT:
				done_cnt = int(ms_counts.get(KIND_USURP_ELDER, 0)) + int(ms_counts.get(KIND_CLAIM_SECT_ELDER_SEAT, 0))
			else:
				done_cnt = int(ms_counts.get(kid, 0))
		var max_pk: int = int(kd.get("max_per_kind", def_max_per_kind))
		if max_pk > 0 and done_cnt >= max_pk:
			weights[i] = 0.0
			continue
		var gate: String = str(kd.get("gate", "none"))
		var w: float = float(kd.get("base_weight", 0.0))
		if gate == "can_forge":
			if not can_forge:
				w = 0.0
		elif gate == "can_clan":
			if not can_clan:
				w = 0.0
		elif gate == "can_usurp":
			if not can_usurp:
				w = 0.0
		elif gate == "ruin_mult":
			w *= r_mult
		elif gate == "can_avenge":
			if not can_avenge:
				w = 0.0
		if w <= 0.0:
			weights[i] = 0.0
			continue
		if has_traits:
			var tw_v: Variant = kd.get("trait_weights", null)
			if tw_v is Dictionary:
				var tw_d: Dictionary = tw_v as Dictionary
				for tk in trait_set:
					if tw_d.has(tk):
						w += float(tw_d[tk])
		if has_mems:
			var mw_v: Variant = kd.get("memory_weights", null)
			if mw_v is Dictionary:
				var mw_d: Dictionary = mw_v as Dictionary
				for mk in mem_counts:
					if mw_d.has(mk):
						w += float(mw_d[mk]) * float(int(mem_counts[mk]))
		w = maxf(0.05, w)
		var mem_already_seen: bool = _AgencyGuards.milestone_mem_already_seen(kid, mem_counts) if has_mems else false
		seen_flags[i] = 1 if mem_already_seen else 0
		if strict_unseen_only and not mem_already_seen: has_unseen_eligible = true
		if done_cnt >= 1:
			var rep_dec: float = float(kd.get("repeat_decay", def_repeat_decay))
			w *= minf(rep_dec, 0.04) if needs_diversity_boost else rep_dec
		elif needs_diversity_boost:
			if not mem_already_seen: w *= 8.0
		elif quiet_sc_pick >= 56:
			w *= 2.0
		if w <= 0.0:
			weights[i] = 0.0
			continue
		weights[i] = w
		total_w += w
		last_valid_id = kid
	if strict_unseen_only:
		var _f_res: Dictionary = _AgencyGuards.apply_strict_unseen_filter(kinds_cfg, weights, seen_flags, mem_counts, has_unseen_eligible)
		total_w = float(_f_res["total_w"]); last_valid_id = str(_f_res["last_valid_id"])
	if total_w <= 0.0:
		if quiet_sc_pick < 56: return ""
		var q_pool: PackedStringArray = [KIND_SECLUSION_TRIAL, KIND_PILGRIMAGE_HOLY_PEAK, KIND_RUIN_PILGRIMAGE, KIND_ALCHEMY_GRAND_CONCOCTION, KIND_TAKE_PROTEGE]
		return _AgencyGuards.pick_diverse_milestone_fallback(q_pool, ms_counts, has_ms_counts, mem_counts, is_sc_pick, rng)
	var roll: float = rng.randf() * total_w
	var acc: float = 0.0
	for i in n_k:
		var wi: float = weights[i]
		if wi <= 0.0:
			continue
		acc += wi
		if roll < acc:
			return str((kinds_cfg[i] as Dictionary).get("id", last_valid_id))
	return last_valid_id


static func _build_season_lookup_cache(
	db: WorldDB,
	need_protege_sects: Dictionary = {},
	need_protege_locs: Dictionary = {},
	need_elder_sects: Dictionary = {},
	need_ruin: bool = true,
	db_cache: Dictionary = {}
) -> Dictionary:
	var need_protege: bool = not need_protege_sects.is_empty() or not need_protege_locs.is_empty()
	var need_elder: bool = not need_elder_sects.is_empty()
	var has_dirty_age: bool = need_protege and db.has_dirty_ages()
	var s2_ages: PackedFloat64Array = db.s2_age_view() if has_dirty_age else PackedFloat64Array()
	var s2_dirty: PackedByteArray = db.s2_age_dirty_view() if has_dirty_age else PackedByteArray()
	var pslot: Dictionary = db.person_slots_view() if has_dirty_age else {}
	var protege_by_sect: Dictionary = {}
	var protege_by_loc: Dictionary = {}
	var elder_rivals_by_sect: Dictionary = {}
	var protege_slots_only: bool = false
	if need_protege or need_elder:
		# Fast C++17 SoA lookup via persistent AgencyWorldState (+ O(dirty) live check); falls back cleanly to dict scan / GDScript.
		var nat_cache: Dictionary = {}
		if db.is_agency_native_ready():
			nat_cache = WorldSimBackend.collect_milestone_lookup_cache_cached(
				db.get_instance_id(),
				db.slot_records_view(),
				db.slot_ids_view(),
				db.ag_nat_dirty_queue_view(),
				need_protege_sects,
				need_protege_locs,
				need_elder_sects
			)
		var sects_tbl: Dictionary = {}
		var people_tbl: Dictionary = {}
		var liv_src_c: Array = []
		if nat_cache.is_empty():
			sects_tbl = db.table_view("sects")
			people_tbl = db.table_view("people")
			liv_src_c = (
				(db.living_raw() if db.is_living_index_ready() else people_tbl.values())
				if not need_protege_locs.is_empty()
				else []
			)
			nat_cache = WorldSimBackend.collect_milestone_lookup_cache(
				sects_tbl, people_tbl, liv_src_c, need_protege_sects, need_protege_locs, need_elder_sects
			)
		if not nat_cache.is_empty():
			protege_slots_only = bool(nat_cache.get("slots_only", false))
			if not protege_slots_only:
				protege_by_sect = nat_cache["protege_by_sect"] as Dictionary
				protege_by_loc = nat_cache["protege_by_loc"] as Dictionary
			elder_rivals_by_sect = nat_cache["elder_rivals_by_sect"] as Dictionary
		else:
			if liv_src_c.is_empty():
				liv_src_c = db.living_raw() if db.is_living_index_ready() else people_tbl.values()
			var use_sect_fast: bool = true
			for sid_k in need_protege_sects:
				var sv: Variant = sects_tbl.get(sid_k, null)
				if not (sv is Dictionary) or not ((sv as Dictionary).get("members", null) is Array) or ((sv as Dictionary)["members"] as Array).is_empty():
					use_sect_fast = false
					break
			if use_sect_fast:
				for sid_e in need_elder_sects:
					var sv2: Variant = sects_tbl.get(sid_e, null)
					if not (sv2 is Dictionary) or not ((sv2 as Dictionary).get("members", null) is Array) or ((sv2 as Dictionary)["members"] as Array).is_empty():
						use_sect_fast = false
						break
			if use_sect_fast:
				var visited_sects: Dictionary = {}
				for sid_k in need_protege_sects:
					visited_sects[sid_k] = true
				for sid_e in need_elder_sects:
					visited_sects[sid_e] = true
				for sid_u in visited_sects:
					var srec: Dictionary = sects_tbl[sid_u] as Dictionary
					var mems: Array = srec["members"] as Array
					var want_p: bool = need_protege_sects.has(sid_u)
					var want_e: bool = need_elder_sects.has(sid_u)
					var p_arr: Array = []
					var e_arr: Array = []
					for raw_mid in mems:
						var cv: Variant = people_tbl.get(raw_mid, null)
						if typeof(cv) != TYPE_DICTIONARY:
							continue
						var c: Dictionary = cv as Dictionary
						if c.get("alive") != true or c.get("is_beast") == true or c.get("is_player") == true:
							continue
						if c.get("sect_id") != sid_u:
							continue
						if want_e:
							var rk_v: Variant = c.get("sect_rank", "")
							var rk_s: String = (rk_v as String if typeof(rk_v) == TYPE_STRING else str(rk_v)).strip_edges().to_lower()
							if _ELDER_RIVAL_RANKS.has(rk_s):
								e_arr.append(c.get("id", raw_mid))
						if want_p:
							var m_v: Variant = c.get("master_id", "")
							if typeof(m_v) == TYPE_STRING and (m_v as String) != "":
								continue
							elif typeof(m_v) != TYPE_STRING and m_v != null and str(m_v).strip_edges() != "":
								continue
							p_arr.append(c)
					if want_p and not p_arr.is_empty():
						protege_by_sect[sid_u] = p_arr
					if want_e and not e_arr.is_empty():
						elder_rivals_by_sect[sid_u] = e_arr
				if not need_protege_locs.is_empty():
					for raw_ploc in liv_src_c:
						if typeof(raw_ploc) != TYPE_DICTIONARY:
							continue
						var c_l: Dictionary = raw_ploc as Dictionary
						if c_l.get("alive") != true or c_l.get("is_beast") == true or c_l.get("is_player") == true:
							continue
						var loc_v: Variant = c_l.get("location_id", null)
						if typeof(loc_v) != TYPE_STRING or not need_protege_locs.has(loc_v):
							continue
						var ml_v: Variant = c_l.get("master_id", "")
						if typeof(ml_v) == TYPE_STRING and (ml_v as String) != "":
							continue
						elif typeof(ml_v) != TYPE_STRING and ml_v != null and str(ml_v).strip_edges() != "":
							continue
						var loc_k: String = loc_v as String
						if not protege_by_loc.has(loc_k):
							protege_by_loc[loc_k] = []
						(protege_by_loc[loc_k] as Array).append(c_l)
			else:
				for raw_p in liv_src_c:
					if not (raw_p is Dictionary):
						continue
					var c: Dictionary = raw_p as Dictionary
					if c.get("alive") != true or c.get("is_beast") == true or c.get("is_player") == true:
						continue
					var c_sect_v: Variant = c.get("sect_id", "")
					var c_sect: String = c_sect_v as String if c_sect_v is String else ""
					var want_elder: bool = need_elder and c_sect != "" and need_elder_sects.has(c_sect)
					var want_p_sect: bool = need_protege and c_sect != "" and need_protege_sects.has(c_sect)
					var c_loc: String = ""
					var want_p_loc: bool = false
					if need_protege and not need_protege_locs.is_empty():
						var c_loc_v: Variant = c.get("location_id", "")
						c_loc = c_loc_v as String if c_loc_v is String else ""
						want_p_loc = c_loc != "" and need_protege_locs.has(c_loc)
					if not want_elder and not want_p_sect and not want_p_loc:
						continue
					var cid_v: Variant = c.get("id", null)
					if not (cid_v is String) or (cid_v as String) == "":
						continue
					var cid: String = cid_v as String
					if want_elder:
						var rk_v: Variant = c.get("sect_rank", "")
						var rk_s: String = (rk_v as String if rk_v is String else str(rk_v)).strip_edges().to_lower()
						if _ELDER_RIVAL_RANKS.has(rk_s):
							if not elder_rivals_by_sect.has(c_sect):
								elder_rivals_by_sect[c_sect] = []
							(elder_rivals_by_sect[c_sect] as Array).append(cid)
					if not want_p_sect and not want_p_loc:
						continue
					var m_v: Variant = c.get("master_id", "")
					if m_v is String and (m_v as String) != "":
						continue
					elif not (m_v is String) and m_v != null and str(m_v).strip_edges() != "":
						continue
					if want_p_sect:
						if not protege_by_sect.has(c_sect):
							protege_by_sect[c_sect] = []
						(protege_by_sect[c_sect] as Array).append(c)
					if want_p_loc:
						if not protege_by_loc.has(c_loc):
							protege_by_loc[c_loc] = []
						(protege_by_loc[c_loc] as Array).append(c)
	var ruin_places: Array[String] = []
	var ruin_entries: Array = []
	if need_ruin:
		var w_rec: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
		var ruins_v: Variant = w_rec.get("ruins", null) if not w_rec.is_empty() else null
		if ruins_v is Array:
			for raw_r in ruins_v as Array:
				if raw_r is Dictionary and bool((raw_r as Dictionary).get("map_active", true)):
					var rd: Dictionary = raw_r as Dictionary
					var pl_id: String = str(rd.get("place_id", "")).strip_edges()
					var r_id: String = str(rd.get("id", "")).strip_edges()
					if pl_id != "":
						ruin_places.append(pl_id)
						ruin_entries.append({"ruin_id": r_id, "place_id": pl_id})
		if ruin_places.is_empty():
			var places_tbl: Dictionary = db.table_view("places")
			var n_pl_r: int = places_tbl.size()
			if not db_cache.is_empty() and int(db_cache.get("static_ruin_n", -1)) == n_pl_r:
				ruin_places = db_cache["static_ruin_places"] as Array[String]
				ruin_entries = db_cache["static_ruin_entries"] as Array
			else:
				for raw_pl in places_tbl.values():
					if raw_pl is Dictionary:
						var pl: Dictionary = raw_pl as Dictionary
						var st: String = str(pl.get("status", "")).strip_edges().to_lower()
						if st == "ruined" or st == "scarred_landmark" or bool(pl.get("ancient", false)):
							var pl_id2: String = str(pl.get("id", ""))
							if pl_id2 != "":
								ruin_places.append(pl_id2)
								ruin_entries.append({"ruin_id": "", "place_id": pl_id2})
				ruin_places.sort()
				ruin_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
					var pa: String = str(a["place_id"])
					var pb: String = str(b["place_id"])
					if pa != pb:
						return pa < pb
					return str(a["ruin_id"]) < str(b["ruin_id"])
				)
				if not db_cache.is_empty():
					db_cache["static_ruin_n"] = n_pl_r
					db_cache["static_ruin_places"] = ruin_places
					db_cache["static_ruin_entries"] = ruin_entries
		else:
			ruin_places.sort()
			ruin_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var pa: String = str(a["place_id"])
				var pb: String = str(b["place_id"])
				if pa != pb:
					return pa < pb
				return str(a["ruin_id"]) < str(b["ruin_id"])
			)
	var ret_cache := {
		"elder_rivals_by_sect": elder_rivals_by_sect,
		"ruin_places": ruin_places,
		"ruin_entries": ruin_entries,
		"has_dirty_age": has_dirty_age,
		"s2_ages": s2_ages,
		"s2_dirty": s2_dirty,
		"pslot": pslot,
	}
	if protege_slots_only:
		ret_cache["protege_slots_only"] = true
	else:
		ret_cache["protege_by_sect"] = protege_by_sect
		ret_cache["protege_by_loc"] = protege_by_loc
	return ret_cache


static func _find_avenge_culprit(db: WorldDB, p: Dictionary, pid: String) -> String:
	if db == null or p.is_empty():
		return ""
	var mems_v: Variant = p.get("memories", null)
	if not (mems_v is Array):
		return ""
	var marr: Array = mems_v as Array
	if marr.is_empty():
		return ""
	var people_tbl: Dictionary = db.table_view("people")
	const CKEYS: PackedStringArray = ["killer_id", "culprit_id", "betrayer_id", "target_id", "other_id"]
	for i in range(marr.size() - 1, -1, -1):
		var mv: Variant = marr[i]
		if not (mv is Dictionary):
			continue
		var md: Dictionary = mv as Dictionary
		var mk: String = str(md.get("kind", "")).strip_edges().to_lower()
		if not (mk in ["kin_slain", "mentor_slain", "bereavement", "betrayal", "betrayed"]):
			continue
		var pv: Variant = md.get("params", null)
		if pv is Dictionary:
			var pd: Dictionary = pv as Dictionary
			for ck in CKEYS:
				var cand: String = str(pd.get(ck, "")).strip_edges()
				if _is_valid_avenge_culprit(people_tbl, pid, cand):
					return cand
		var ref_s: String = str(md.get("ref_id", "")).strip_edges()
		if _is_valid_avenge_culprit(people_tbl, pid, ref_s):
			return ref_s
	return ""


static func _is_valid_avenge_culprit(people_tbl: Dictionary, pid: String, cid: String) -> bool:
	if cid == "" or cid == pid:
		return false
	var cv: Variant = people_tbl.get(cid, null)
	if not (cv is Dictionary):
		return false
	var cr: Dictionary = cv as Dictionary
	if cr.get("alive") != true:
		return false
	if cr.get("is_beast") == true or cr.get("is_player") == true:
		return false
	return true


static func _pick_intent_target(
	db: WorldDB, p: Dictionary, pid: String, kind: String, rng: RandomNumberGenerator, season_cache: Dictionary = {}
) -> String:
	match kind:
		KIND_TAKE_PROTEGE:
			return _find_protege_candidate(db, pid, p, rng, season_cache)
		KIND_USURP_ELDER, KIND_CLAIM_SECT_ELDER_SEAT:
			return _find_elder_rival(db, pid, str(p.get("sect_id", "")), rng, season_cache)
		KIND_RUIN_PILGRIMAGE, KIND_PILGRIMAGE_HOLY_PEAK:
			return _pick_ruin_or_landmark(db, p, rng, season_cache)
		KIND_AVENGE_FALLEN_KIN:
			return _find_avenge_culprit(db, p, pid)
		_:
			return ""


static func _is_spouse_or_sworn_pair(
	db: WorldDB, master_id: String, master: Dictionary, cand_id: String, cand: Dictionary
) -> bool:
	if str(master.get("spouse_id", "")).strip_edges() == cand_id or str(cand.get("spouse_id", "")).strip_edges() == master_id or str(master.get("master_id", "")).strip_edges() == cand_id:
		return true
	if db != null and (
		Ties.has_pin(db, master_id, cand_id, "dao_lu")
		or _AgencyGuards.is_past_or_current_ket_nghia(db, master, cand, master_id, cand_id)
		or Ties.has_pin(db, master_id, cand_id, "su_do")
		or Ties.is_past_or_current_spouse(db, master_id, cand_id)
		or _AgencyGuards.is_pending_tie_pair(db, master_id, cand_id)
	):
		return true
	return false


static func _blocked_protege_set(db: WorldDB, master_id: String, master: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var sp: String = str(master.get("spouse_id", "")).strip_edges()
	if sp != "": out[sp] = true
	var psp_v: Variant = master.get("past_spouses", null)
	if psp_v is Array:
		for raw_ps in psp_v as Array:
			var ps_s: String = str(raw_ps).strip_edges()
			if ps_s != "": out[ps_s] = true
	var pkn_v: Variant = master.get("past_ket_nghia", null)
	if pkn_v is Array:
		for raw_pk in pkn_v as Array:
			var pk_s: String = str(raw_pk).strip_edges()
			if pk_s != "": out[pk_s] = true
	var ldl_s: String = str(master.get("late_dao_lu", "")).strip_edges()
	if ldl_s != "": out[ldl_s] = true
	var mm: String = str(master.get("master_id", "")).strip_edges()
	if mm != "": out[mm] = true
	if db != null and master_id != "":
		if db.is_tie_index_ready():
			var bkt_v: Variant = db.tie_index_view().get(master_id, null)
			if bkt_v is Dictionary and not (bkt_v as Dictionary).is_empty():
				var ties_tbl: Dictionary = db.table_view("ties")
				for rid in bkt_v as Dictionary:
					var r: Variant = ties_tbl.get(rid, null)
					if r is Dictionary:
						var rd: Dictionary = r as Dictionary; var pin_v: Variant = rd.get("pin", null)
						if pin_v is Dictionary and ((pin_v as Dictionary).has("dao_lu") or (pin_v as Dictionary).has("ket_nghia") or (pin_v as Dictionary).has("su_do")):
							var ta: String = str(rd.get("a", ""))
							var other_id: String = str(rd.get("b", "")) if ta == master_id else ta
							if other_id != "": out[other_id] = true
		else:
			for r in db.ties_of(master_id):
				if r is Dictionary:
					var rd: Dictionary = r as Dictionary; var pin_v: Variant = rd.get("pin", null)
					if pin_v is Dictionary and ((pin_v as Dictionary).has("dao_lu") or (pin_v as Dictionary).has("ket_nghia") or (pin_v as Dictionary).has("su_do")):
						var ta: String = str(rd.get("a", ""))
						var other_id: String = str(rd.get("b", "")) if ta == master_id else ta
						if other_id != "": out[other_id] = true
		_AgencyGuards.merge_pending_tie_queue_blocks(db, {master_id: out})
	return out


static func _is_valid_protege_candidate(db: WorldDB, master_id: String, master: Dictionary, cand_id: String) -> bool:
	if cand_id == "" or cand_id == master_id:
		return false
	var cv: Variant = db.table_view("people").get(cand_id, null)
	if not (cv is Dictionary):
		return false
	var c: Dictionary = cv as Dictionary
	if c.get("alive") != true or c.get("is_beast") == true or c.get("is_player") == true:
		return false
	if str(c.get("master_id", "")).strip_edges() != "":
		return false
	if str(c.get("parent_id", "")) == master_id or str(master.get("parent_id", "")) == cand_id:
		return false
	if _is_spouse_or_sworn_pair(db, master_id, master, cand_id, c):
		return false
	return int(c.get("realm_index", 0)) <= int(master.get("realm_index", 0))


static func _find_protege_candidate(
	db: WorldDB, master_id: String, master: Dictionary, rng: RandomNumberGenerator, season_cache: Dictionary = {}
) -> String:
	var sect_id: String = str(master.get("sect_id", "")).strip_edges()
	var loc_id: String = str(master.get("location_id", "")).strip_edges()
	var m_realm: int = int(master.get("realm_index", 0))
	var m_par: String = str(master.get("parent_id", ""))
	var has_cache_meta: bool = season_cache.has("has_dirty_age")
	var has_dirty_age: bool = bool(season_cache["has_dirty_age"]) if has_cache_meta else db.has_dirty_ages()
	var s2_ages: PackedFloat64Array = (season_cache["s2_ages"] as PackedFloat64Array) if has_cache_meta else (db.s2_age_view() if has_dirty_age else PackedFloat64Array())
	var s2_dirty: PackedByteArray = (season_cache["s2_dirty"] as PackedByteArray) if has_cache_meta else (db.s2_age_dirty_view() if has_dirty_age else PackedByteArray())
	var pslot: Dictionary = (season_cache["pslot"] as Dictionary) if has_cache_meta else (db.person_slots_view() if has_dirty_age else {})
	var m_age: float = float(master.get("age", 30.0))
	if has_dirty_age:
		var m_sl_v: Variant = pslot.get(master_id, null)
		if m_sl_v != null:
			var m_sl: int = int(m_sl_v)
			if m_sl >= 0 and m_sl < s2_dirty.size() and s2_dirty[m_sl] == 1 and m_sl < s2_ages.size():
				m_age = s2_ages[m_sl]
	var blocked_cands: Dictionary
	var bpm_v: Variant = season_cache.get("_blocked_proteges_by_master", null)
	if bpm_v is Dictionary and (bpm_v as Dictionary).has(master_id):
		blocked_cands = (bpm_v as Dictionary)[master_id] as Dictionary
	else:
		blocked_cands = _blocked_protege_set(db, master_id, master)
		if bpm_v is Dictionary:
			(bpm_v as Dictionary)[master_id] = blocked_cands
	if season_cache.get("protege_slots_only", false) and db.is_agency_native_ready() and db.is_people_soa_ready():
		var fp_p: Dictionary = _ms_fp_params
		fp_p["mode"] = "find_protege"; fp_p["db_id"] = db.get_instance_id(); fp_p["pid"] = master_id
		fp_p["p"] = master; fp_p["rng_state"] = rng.state; fp_p["slot_ids"] = db.slot_ids_view()
		fp_p["slot_recs"] = db.slot_records_view(); fp_p["s2_parent_slot"] = db.s2_parent_slot_view()
		fp_p["has_dirty_age"] = has_dirty_age; fp_p["s2_ages"] = s2_ages if not s2_ages.is_empty() else db.s2_age_view()
		fp_p["s2_dirty"] = s2_dirty; fp_p["pslot"] = pslot if not pslot.is_empty() else db.person_slots_view()
		fp_p["taken_proteges"] = season_cache.get("_taken_proteges", {}); fp_p["blocked_cands"] = blocked_cands
		var fp_res: Dictionary = WorldSimBackend.milestone_commit_events_batch(fp_p)
		fp_p.clear()
		if bool(fp_res.get("hit", false)):
			rng.state = int(fp_res["rng_state"])
			return str(fp_res["pid"])
	var sect_junior: Array[String] = []
	var sect_lower: Array[String] = []
	var sect_peer: Array[String] = []
	var loc_junior: Array[String] = []
	var loc_other: Array[String] = []
	if season_cache.has("protege_by_sect"):
		if sect_id != "":
			var s_list: Array = (season_cache["protege_by_sect"] as Dictionary).get(sect_id, []) as Array
			for item in s_list:
				var c_s: Dictionary = item as Dictionary
				var cid: String = str(c_s.get("id", ""))
				if cid == master_id or int(c_s.get("realm_index", 0)) > m_realm or str(c_s.get("parent_id", "")) == master_id or m_par == cid:
					continue
				if blocked_cands.has(cid) or str(c_s.get("spouse_id", "")).strip_edges() == master_id:
					continue
				if str(c_s.get("master_id", "")).strip_edges() != "":
					continue
				var c_realm: int = int(c_s.get("realm_index", 0))
				var c_age: float = float(c_s.get("age", 30.0))
				if has_dirty_age:
					var c_sl_v: Variant = pslot.get(cid, null)
					if c_sl_v != null:
						var c_sl: int = int(c_sl_v)
						if c_sl >= 0 and c_sl < s2_dirty.size() and s2_dirty[c_sl] == 1 and c_sl < s2_ages.size():
							c_age = s2_ages[c_sl]
				var is_younger: bool = c_age < m_age
				if c_realm < m_realm and is_younger:
					sect_junior.append(cid)
				elif c_realm < m_realm:
					sect_lower.append(cid)
				else:
					sect_peer.append(cid)
		if sect_junior.is_empty() and sect_lower.is_empty() and loc_id != "":
			var l_list: Array = (season_cache["protege_by_loc"] as Dictionary).get(loc_id, []) as Array
			for item2 in l_list:
				var c_l: Dictionary = item2 as Dictionary
				var cid2: String = str(c_l.get("id", ""))
				if cid2 == master_id or int(c_l.get("realm_index", 0)) > m_realm or str(c_l.get("parent_id", "")) == master_id or m_par == cid2:
					continue
				if blocked_cands.has(cid2) or str(c_l.get("spouse_id", "")).strip_edges() == master_id:
					continue
				if sect_id != "" and str(c_l.get("sect_id", "")) == sect_id:
					continue
				if str(c_l.get("master_id", "")).strip_edges() != "":
					continue
				var c_realm2: int = int(c_l.get("realm_index", 0))
				var c_age2: float = float(c_l.get("age", 30.0))
				if has_dirty_age:
					var c_sl_v2: Variant = pslot.get(cid2, null)
					if c_sl_v2 != null:
						var c_sl2: int = int(c_sl_v2)
						if c_sl2 >= 0 and c_sl2 < s2_dirty.size() and s2_dirty[c_sl2] == 1 and c_sl2 < s2_ages.size():
							c_age2 = s2_ages[c_sl2]
				if c_realm2 < m_realm and c_age2 < m_age:
					loc_junior.append(cid2)
				else:
					loc_other.append(cid2)
	else:
		var living_src: Array = db.living_raw() if db.is_living_index_ready() else db.table_view("people").values()
		for raw_p in living_src:
			if not (raw_p is Dictionary):
				continue
			var c: Dictionary = raw_p as Dictionary
			if c.get("alive") != true or c.get("is_beast") == true or c.get("is_player") == true:
				continue
			var cid_v: Variant = c.get("id", null)
			if not (cid_v is String):
				continue
			var cid: String = cid_v as String
			if cid == "" or cid == master_id:
				continue
			var c_realm: int = int(c.get("realm_index", 0))
			if c_realm > m_realm:
				continue
			if str(c.get("master_id", "")).strip_edges() != "":
				continue
			if str(c.get("parent_id", "")) == master_id or m_par == cid:
				continue
			if blocked_cands.has(cid) or str(c.get("spouse_id", "")).strip_edges() == master_id:
				continue
			var c_age: float = float(c.get("age", 30.0))
			if has_dirty_age:
				var c_sl_v: Variant = pslot.get(cid, null)
				if c_sl_v != null:
					var c_sl: int = int(c_sl_v)
					if c_sl >= 0 and c_sl < s2_dirty.size() and s2_dirty[c_sl] == 1 and c_sl < s2_ages.size():
						c_age = s2_ages[c_sl]
			var is_younger: bool = c_age < m_age
			if sect_id != "" and str(c.get("sect_id", "")) == sect_id:
				if c_realm < m_realm and is_younger:
					sect_junior.append(cid)
				elif c_realm < m_realm:
					sect_lower.append(cid)
				else:
					sect_peer.append(cid)
			elif loc_id != "" and str(c.get("location_id", "")) == loc_id:
				if c_realm < m_realm and is_younger:
					loc_junior.append(cid)
				else:
					loc_other.append(cid)
	var pool: Array[String] = sect_junior
	if pool.is_empty():
		pool = sect_lower
	if pool.is_empty():
		pool = loc_junior
	if pool.is_empty():
		pool = sect_peer
	if pool.is_empty():
		pool = loc_other
	if pool.is_empty():
		return ""
	pool.sort()
	return pool[0] if pool.size() == 1 else pool[rng.randi_range(0, pool.size() - 1)]


static func _is_valid_elder_rival(db: WorldDB, pid: String, sect_id: String, cand_id: String) -> bool:
	if cand_id == "" or cand_id == pid or sect_id == "":
		return false
	var cv: Variant = db.table_view("people").get(cand_id, null)
	if not (cv is Dictionary):
		return false
	var c: Dictionary = cv as Dictionary
	if c.get("alive") != true or c.get("is_beast") == true or c.get("is_player") == true:
		return false
	if str(c.get("sect_id", "")) != sect_id:
		return false
	return _ELDER_RIVAL_RANKS.has(str(c.get("sect_rank", "")).strip_edges().to_lower())


static func _find_elder_rival(
	db: WorldDB, pid: String, sect_id: String, rng: RandomNumberGenerator, season_cache: Dictionary = {}
) -> String:
	if sect_id == "":
		return ""
	var cands: Array[String] = []
	if season_cache.has("elder_rivals_by_sect"):
		var raw_list: Array = (season_cache["elder_rivals_by_sect"] as Dictionary).get(sect_id, []) as Array
		for raw_cid in raw_list:
			var cid: String = str(raw_cid)
			if cid != "" and cid != pid:
				cands.append(cid)
	else:
		var living_src: Array = db.living_raw() if db.is_living_index_ready() else db.table_view("people").values()
		for raw_p in living_src:
			if not (raw_p is Dictionary):
				continue
			var c: Dictionary = raw_p as Dictionary
			if c.get("alive") != true or c.get("is_beast") == true or c.get("is_player") == true:
				continue
			if str(c.get("sect_id", "")) != sect_id:
				continue
			var cid: String = str(c.get("id", ""))
			if cid == "" or cid == pid:
				continue
			if _ELDER_RIVAL_RANKS.has(str(c.get("sect_rank", "")).strip_edges().to_lower()):
				cands.append(cid)
	if cands.is_empty():
		return ""
	cands.sort()
	return cands[0] if cands.size() == 1 else cands[rng.randi_range(0, cands.size() - 1)]


static func _pick_ruin_or_landmark_info(
	db: WorldDB, p: Dictionary, rng: RandomNumberGenerator, season_cache: Dictionary = {}
) -> Dictionary:
	if not season_cache.is_empty() and season_cache.has("ruin_entries"):
		var cached_e: Array = season_cache.get("ruin_entries", []) as Array
		if cached_e.is_empty():
			return {"ruin_id": "", "place_id": str(p.get("location_id", ""))}
		var picked_c: Dictionary = (
			cached_e[0] as Dictionary if cached_e.size() == 1 else cached_e[rng.randi_range(0, cached_e.size() - 1)] as Dictionary
		)
		return {"ruin_id": str(picked_c.get("ruin_id", "")), "place_id": str(picked_c.get("place_id", ""))}
	var w_rec: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	var ruins_v: Variant = w_rec.get("ruins", null) if not w_rec.is_empty() else null
	var cands: Array = []
	if ruins_v is Array:
		for raw_r in ruins_v as Array:
			if raw_r is Dictionary and bool((raw_r as Dictionary).get("map_active", true)):
				var rd: Dictionary = raw_r as Dictionary
				var pl_id: String = str(rd.get("place_id", "")).strip_edges()
				var r_id: String = str(rd.get("id", "")).strip_edges()
				if pl_id != "":
					cands.append({"ruin_id": r_id, "place_id": pl_id})
	if cands.is_empty():
		for raw_pl in db.table_view("places").values():
			if raw_pl is Dictionary:
				var pl: Dictionary = raw_pl as Dictionary
				var st: String = str(pl.get("status", "")).strip_edges().to_lower()
				if st == "ruined" or st == "scarred_landmark" or bool(pl.get("ancient", false)):
					var pl_id: String = str(pl.get("id", ""))
					if pl_id != "":
						cands.append({"ruin_id": "", "place_id": pl_id})
	if cands.is_empty():
		return {"ruin_id": "", "place_id": str(p.get("location_id", ""))}
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: String = str(a["place_id"])
		var pb: String = str(b["place_id"])
		if pa != pb:
			return pa < pb
		return str(a["ruin_id"]) < str(b["ruin_id"])
	)
	var picked: Dictionary = cands[0] as Dictionary if cands.size() == 1 else cands[rng.randi_range(0, cands.size() - 1)] as Dictionary
	return {"ruin_id": str(picked.get("ruin_id", "")), "place_id": str(picked.get("place_id", ""))}


static func _pick_ruin_or_landmark(
	db: WorldDB, p: Dictionary, rng: RandomNumberGenerator, season_cache: Dictionary = {}
) -> String:
	return str(_pick_ruin_or_landmark_info(db, p, rng, season_cache).get("place_id", ""))


static func _is_already_elder_or_higher(sect_rank: String) -> bool:
	return _ELDER_OR_HIGHER_RANKS.has(sect_rank.strip_edges().to_lower())


static func _has_claimed_elder_in_sect(p: Dictionary, sect_id: String) -> bool:
	var clean_sid: String = sect_id.strip_edges()
	if clean_sid == "":
		return false
	var ag_v: Variant = p.get("agent", null)
	if ag_v is Dictionary:
		var ec_v: Variant = (ag_v as Dictionary).get("elder_claimed_sects", null)
		if ec_v is Dictionary and bool((ec_v as Dictionary).get(clean_sid, false)):
			return true
	var ec_p: Variant = p.get("elder_claimed_sects", null)
	if ec_p is Dictionary and bool((ec_p as Dictionary).get(clean_sid, false)):
		return true
	var mem_v: Variant = p.get("memories", null)
	if mem_v is Array:
		for raw_m in mem_v as Array:
			if raw_m is Dictionary and str((raw_m as Dictionary).get("kind", "")) == "usurped_elder":
				var mp_v: Variant = (raw_m as Dictionary).get("params", null)
				if mp_v is Dictionary and str((mp_v as Dictionary).get("sect_id", "")).strip_edges() == clean_sid:
					return true
	var ll_v: Variant = p.get("life_ledger", null)
	if ll_v is Array:
		for raw_l in ll_v as Array:
			if raw_l is Dictionary and str((raw_l as Dictionary).get("kind", "")) == "sect_elder":
				if str((raw_l as Dictionary).get("sect_id", "")).strip_edges() == clean_sid:
					return true
	return false


static func _record_elder_seat_claimed(ag_d: Dictionary, sect_id: String) -> void:
	var clean_sid: String = sect_id.strip_edges()
	if clean_sid == "":
		return
	var ec_v: Variant = ag_d.get("elder_claimed_sects", null)
	var ec_d: Dictionary = ec_v as Dictionary if ec_v is Dictionary else {}
	ec_d[clean_sid] = true
	ag_d["elder_claimed_sects"] = ec_d


static func _extract_surname(actor_name: String) -> String:
	return _DaoLineages.extract_surname(actor_name)


static func _build_name_parts(p: Dictionary, creation_kind: String, rng: RandomNumberGenerator) -> Dictionary:
	var ck: String = "art" if creation_kind == "art" else "relic"
	var p_raw: int = int(rng.randi()) % _NAME_PREFIX_MOD
	var c_raw: int = int(rng.randi()) % _NAME_CORE_MOD
	var s_raw: int = int(rng.randi()) % _NAME_SUFFIX_MOD
	var sn: String = _extract_surname(str(p.get("name", "")))
	var p_clean: int = _avoid_doubled_prefix_idx(ck == "relic", sn, p_raw, c_raw, s_raw)
	return {
		"p": p_clean,
		"c": c_raw,
		"s": s_raw,
		"k": ck,
		"surname": sn,
	}


static func _build_lineage_parts(
	p: Dictionary, pid: String, lin_kind: String, rng: RandomNumberGenerator
) -> Dictionary:
	var clean_kind: String = _DaoLineages.KIND_BLOOD if lin_kind == _DaoLineages.KIND_BLOOD else _DaoLineages.KIND_SU_MON
	var actor_name: String = str(p.get("name", pid)).strip_edges()
	var surname_tok: String = _extract_surname(actor_name)
	var founder_tok: String = surname_tok if clean_kind == _DaoLineages.KIND_BLOOD else actor_name
	return {
		"founder": founder_tok,
		"surname": surname_tok,
		"kind": clean_kind,
		"style": int(rng.randi()) % _LINEAGE_STYLE_MOD,
	}


static func _primary_trait(p: Dictionary) -> String:
	var nt_v: Variant = p.get("npc_traits", null)
	if nt_v is Dictionary:
		var pers_v: Variant = (nt_v as Dictionary).get("personality", null)
		if pers_v is Array and not (pers_v as Array).is_empty():
			var first: Variant = (pers_v as Array)[0]
			return str((first as Dictionary).get("id", "")) if first is Dictionary else str(first)
	return ""


static func _entity_name_fast(db: WorldDB, eid: String, people_tbl: Dictionary, season_cache: Dictionary) -> String:
	if eid == "":
		return ""
	var pv: Variant = people_tbl.get(eid, null)
	if typeof(pv) == TYPE_DICTIONARY:
		return str((pv as Dictionary).get("name", eid))
	var places_tbl: Dictionary = (
		season_cache["_places_tbl"] as Dictionary
		if season_cache.has("_places_tbl")
		else db.table_view("places")
	)
	var plv: Variant = places_tbl.get(eid, null)
	if typeof(plv) == TYPE_DICTIONARY:
		return str((plv as Dictionary).get("name", eid))
	return eid


static func _entity_name(db: WorldDB, eid: String) -> String:
	if db == null or eid == "":
		return ""
	var pv: Variant = db.table_view("people").get(eid, null)
	if pv is Dictionary:
		return str((pv as Dictionary).get("name", eid))
	var plv: Variant = db.table_view("places").get(eid, null)
	if plv is Dictionary:
		return str((plv as Dictionary).get("name", eid))
	return eid
