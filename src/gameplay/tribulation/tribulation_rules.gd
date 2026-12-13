class_name TribulationRules
extends RefCounted
## Pure rules, formulas, draw, hashing, and data linting for Heavenly Tribulation (Thiên Kiếp).

const RULES_FILE := "tribulation_rules"
const BOSSES_FILE := "tribulation_bosses"
const ASCENSION_STEP_ID := "hoa_than_to_ascension"
const THREAT_KINDS := ["body", "qi", "soul"]
const NON_STACKABLE_REWARD_KINDS := ["treasure", "herb", "artifact", "cong_phap"]
const HEAL_SUPPRESSED_STATS := [
	"health_regen_pct",
	"health_regen_inc_pct",
	"healing_pct",
	"healing_taken_pct",
	"leech_health_pct",
]
const EPS := 1e-9


## Returns the raw tribulation_rules.json dictionary from [param gd].
static func config(gd: GameData) -> Dictionary:
	return gd.file(RULES_FILE)


## Returns true when Heavenly Tribulation is enabled in config (AC-TK-04; false keeps Realms fallback).
static func is_enabled(gd: GameData) -> bool:
	return bool(config(gd).get("tribulation_enabled", true))


## Returns the breakthrough tribulation step row whose from_realm matches [param from_realm_idx],
## or {} if unlisted. Skips Ascension-only steps ([code]is_ascension: true[/code]); use
## [method ascension_step] or [method step_by_id] for [constant ASCENSION_STEP_ID].
static func step_for(gd: GameData, from_realm_idx: int) -> Dictionary:
	var cfg: Dictionary = config(gd)
	for step in cfg.get("tribulation_steps", []):
		if not (step is Dictionary):
			continue
		if bool((step as Dictionary).get("is_ascension", false)):
			continue
		var from_idx: int = gd.realm_index(str(step.get("from_realm", "")))
		if from_idx == from_realm_idx and from_idx >= 0:
			return step
	return {}


## Returns the tribulation step row with [param step_id], or {} if not found.
static func step_by_id(gd: GameData, step_id: String) -> Dictionary:
	var cfg: Dictionary = config(gd)
	for step in cfg.get("tribulation_steps", []):
		if step is Dictionary and str(step.get("id", "")) == step_id:
			return step
	return {}


## Returns the Lv 110 Ascension tribulation step ([constant ASCENSION_STEP_ID]), or {} if absent.
static func ascension_step(gd: GameData) -> Dictionary:
	return step_by_id(gd, ASCENSION_STEP_ID)


## True when [param c] meets the Lv 110 Hóa Thần pinnacle requirement to attempt Ascension.
static func can_attempt_ascension(c: Character, gd: GameData) -> bool:
	if c == null or gd == null:
		return false
	var step: Dictionary = ascension_step(gd)
	var req_lvl: int = int(step.get("required_level", gd.ladder().level_cap))
	return c.level >= req_lvl and CultivationRules.is_capped(c, gd)


## True when attempting Ascension requires running the 4-wave [constant ASCENSION_STEP_ID] tribulation.
## Returns false when Heavenly Tribulation is disabled (Ascension Ritual completes without a fight).
static func should_trigger_ascension(gd: GameData, c: Character, session_enabled: Variant = null) -> bool:
	var on: bool = bool(session_enabled) if session_enabled != null else is_enabled(gd)
	return on and can_attempt_ascension(c, gd) and not ascension_step(gd).is_empty()


## Resolves the Dao Heart / Heart Demon readiness thresholds for [param step].
static func step_dao_tam_thresholds(step: Dictionary) -> Dictionary:
	var raw: Variant = step.get("dao_tam_thresholds", null)
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		var d: Dictionary = raw as Dictionary
		return {
			"safe": float(d.get("safe", 70.0)),
			"danger": float(d.get("danger", 45.0)),
			"tam_ma_warn": float(d.get("tam_ma_warn", 25.0)),
		}
	return {"safe": 70.0, "danger": 45.0, "tam_ma_warn": 25.0}


## Returns ordered wave-domain descriptors for [param step] without ever disclosing hidden boss IDs.
static func step_wave_domains(gd: GameData, step: Dictionary) -> Array:
	if step.is_empty():
		return []
	var explicit: Variant = step.get("wave_domains", null)
	if explicit is Array and not (explicit as Array).is_empty():
		var out: Array = []
		for row in explicit as Array:
			if row is Dictionary:
				out.append((row as Dictionary).duplicate(true))
		return out
	var step_id: String = str(step.get("id", ""))
	var kinds_present: Dictionary = {}
	var has_heart_demon: bool = false
	for b in bosses_for_step(gd, step_id):
		if not (b is Dictionary):
			continue
		var mk: String = str((b as Dictionary).get("main_kind", ""))
		if mk != "":
			kinds_present[mk] = true
		var tags: Array = Array((b as Dictionary).get("build", {}).get("tags", []))
		if mk == "soul" or ("demonic" in tags) or ("ghost" in tags):
			has_heart_demon = true
	var fallback: Array = []
	if kinds_present.has("body"):
		fallback.append({"wave": 0, "domain": "body", "label": "Body / Physical"})
	if kinds_present.has("qi"):
		fallback.append({"wave": 0, "domain": "qi", "label": "Qi / Elemental"})
	if kinds_present.has("soul"):
		fallback.append(
			{
				"wave": 0,
				"domain": "soul",
				"label": "Soul / Heart Demon" if has_heart_demon else "Soul",
			}
		)
	return fallback


## Resolves the effective [code]pool_ramp[/code] for [param step] with precedence:
## [param rules_override] > [param step] > top-level [param rules] > 1.5.
static func step_pool_ramp(rules: Dictionary, step: Dictionary, rules_override: Dictionary = {}) -> float:
	if rules_override.has("pool_ramp"):
		return float(rules_override["pool_ramp"])
	if step.has("pool_ramp"):
		return float(step["pool_ramp"])
	return float(rules.get("pool_ramp", 1.5))


## Resolves the effective [code]bm_max[/code] for [param step] with precedence:
## [param rules_override] > [param step] > top-level [param rules] > 1.5.
static func step_bm_max(rules: Dictionary, step: Dictionary, rules_override: Dictionary = {}) -> float:
	if rules_override.has("bm_max"):
		return float(rules_override["bm_max"])
	if step.has("bm_max"):
		return float(step["bm_max"])
	return float(rules.get("bm_max", 1.5))


## Resolves the effective [code]tempered_buff_w[/code] budget for [param step] with precedence:
## [param rules_override] > [param step] > top-level [param rules] > 60.0.
static func step_tempered_buff_w(rules: Dictionary, step: Dictionary, rules_override: Dictionary = {}) -> float:
	if rules_override.has("tempered_buff_w"):
		return float(rules_override["tempered_buff_w"])
	if step.has("tempered_buff_w"):
		return float(step["tempered_buff_w"])
	return float(rules.get("tempered_buff_w", 60.0))


## Resolves the effective [code]baseline_ref[/code] ({off, ehp}) for [param step] with precedence:
## [param rules_override] > [param step] > top-level [param rules] > {off: 1500.0, ehp: 9400.0}.
static func step_baseline_ref(rules: Dictionary, step: Dictionary, rules_override: Dictionary = {}) -> Dictionary:
	var fallback := {"off": 1500.0, "ehp": 9400.0}
	if rules_override.get("baseline_ref") is Dictionary and not (rules_override["baseline_ref"] as Dictionary).is_empty():
		return rules_override["baseline_ref"] as Dictionary
	if step.get("baseline_ref") is Dictionary and not (step["baseline_ref"] as Dictionary).is_empty():
		return step["baseline_ref"] as Dictionary
	if rules.get("baseline_ref") is Dictionary and not (rules["baseline_ref"] as Dictionary).is_empty():
		return rules["baseline_ref"] as Dictionary
	return fallback


## Resolves the effective [code]pool_target[/code] for [param step] with precedence:
## [param rules_override] > [param step] > top-level [param rules] > 6.
static func step_pool_target(rules: Dictionary, step: Dictionary, rules_override: Dictionary = {}) -> int:
	if rules_override.has("pool_target"):
		return int(rules_override["pool_target"])
	if step.has("pool_target"):
		return int(step["pool_target"])
	return int(rules.get("pool_target", 6))


## Resolves the effective [code]rest_pulses[/code] for [param step] with precedence:
## [param params] > [param rules_override] > [param step] > top-level [param rules] > 8.
static func step_rest_pulses(
	rules: Dictionary, step: Dictionary, rules_override: Dictionary = {}, params: Dictionary = {}
) -> int:
	if params.has("rest_pulses"):
		return int(params["rest_pulses"])
	if rules_override.has("rest_pulses"):
		return int(rules_override["rest_pulses"])
	if step.has("rest_pulses"):
		return int(step["rest_pulses"])
	return int(rules.get("rest_pulses", 8))


## Resolves the effective Sanctuary / Array rest-pulse scale from [param rules_override] > [param rules] > 10.0.
static func sanctuary_rest_pulse_scale(rules: Dictionary, rules_override: Dictionary = {}) -> float:
	if rules_override.has("sanctuary_rest_pulse_scale"):
		return maxf(0.0, float(rules_override["sanctuary_rest_pulse_scale"]))
	return maxf(0.0, float(rules.get("sanctuary_rest_pulse_scale", 10.0)))


## Resolves the effective Sanctuary / Array m_eff floor from [param rules_override] > [param rules] > 0.5.
static func sanctuary_m_eff_floor(rules: Dictionary, rules_override: Dictionary = {}) -> float:
	if rules_override.has("sanctuary_m_eff_floor"):
		return maxf(0.0, float(rules_override["sanctuary_m_eff_floor"]))
	return maxf(0.0, float(rules.get("sanctuary_m_eff_floor", 0.5)))


## Shared effective rules resolver for both [method ascension_preview] / [method inspect_loadout_warnings]
## and [method TribulationRunner.run] / [method TribulationRunner.run_ascension] (Codex #16, Opus P2-14/P2-15).
## Computes effective wave count, rest pulses (including data-driven Sanctuary bonus pulses with float-safe
## [code]floori((s - 1.0) * scale + 1e-9)[/code]), Sanctuary m_eff floor, tempered buff parity, and
## disabled-mode zero-wave text in one place.
static func effective_step_rules(
	gd: GameData,
	step: Dictionary,
	enabled: bool = true,
	sanctuary_prep_mult: float = 1.0,
	rules_override: Dictionary = {},
	params: Dictionary = {}
) -> Dictionary:
	var rules: Dictionary = config(gd) if gd != null else {}
	var eff_sanc: float = maxf(1.0, sanctuary_prep_mult)
	var pulse_scale: float = sanctuary_rest_pulse_scale(rules, rules_override)
	var m_floor: float = sanctuary_m_eff_floor(rules, rules_override)
	var base_wave_count: int = 0
	if params.has("wave_count"):
		base_wave_count = int(params["wave_count"])
	elif rules_override.has("wave_count"):
		base_wave_count = int(rules_override["wave_count"])
	elif not step.is_empty():
		base_wave_count = int(step.get("wave_count", rules.get("wave_count", 3)))
	elif not params.is_empty():
		base_wave_count = int(rules.get("wave_count", 3))
	var wave_count: int = base_wave_count if enabled else 0
	var base_rest_pulses: int = step_rest_pulses(rules, step, rules_override, params)
	var bonus_rest_pulses: int = (
		floori((eff_sanc - 1.0) * pulse_scale + EPS)
		if (enabled and eff_sanc > 1.0 + EPS and pulse_scale > 0.0)
		else 0
	)
	var rest_pulses: int = (base_rest_pulses + bonus_rest_pulses) if enabled else 0
	var is_asc: bool = bool(step.get("is_ascension", false)) or str(step.get("id", "")) == ASCENSION_STEP_ID
	var disabled_note: String = (
		"Heavenly Tribulation disabled — Ascension Ritual completes without combat (0 waves)."
		if is_asc
		else "Heavenly Tribulation disabled — breakthrough completes without combat (0 waves)."
	)
	var requires_combat: bool = enabled and wave_count > 0 and not step.is_empty()
	var tempered_buff_w: float = step_tempered_buff_w(rules, step, rules_override) if enabled else 0.0
	var tempered_buff: Dictionary = (
		(step.get("tempered_buff", {}) as Dictionary).duplicate(true)
		if (enabled and step.get("tempered_buff") is Dictionary)
		else {}
	)
	var wave_domains: Array = step_wave_domains(gd, step) if (enabled and gd != null and not step.is_empty()) else []
	return {
		"enabled": enabled,
		"requires_combat": requires_combat,
		"base_wave_count": base_wave_count,
		"wave_count": wave_count,
		"base_rest_pulses": base_rest_pulses,
		"bonus_rest_pulses": bonus_rest_pulses,
		"rest_pulses": rest_pulses,
		"sanctuary_prep_mult": eff_sanc,
		"sanctuary_rest_pulse_scale": pulse_scale,
		"sanctuary_m_eff_floor": m_floor,
		"tempered_buff_w": tempered_buff_w,
		"tempered_buff": tempered_buff,
		"wave_domains": wave_domains,
		"disabled_note": disabled_note,
	}


## Resolves the effective [code]targets[/code] dictionary for [param step_id], shallow-merging
## top-level [code]targets[/code] -> per-step [code]targets[/code] -> [param rules_override.targets].
static func step_targets(gd: GameData, step_id: String = "", rules_override: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = config(gd)
	var out: Dictionary = (cfg.get("targets", {}) as Dictionary).duplicate(true) if cfg.get("targets") is Dictionary else {}
	if step_id != "":
		var step: Dictionary = step_by_id(gd, step_id)
		if step.get("targets") is Dictionary:
			for tk in (step["targets"] as Dictionary):
				out[tk] = (step["targets"] as Dictionary)[tk]
	if rules_override.get("targets") is Dictionary:
		for ok in (rules_override["targets"] as Dictionary):
			out[ok] = (rules_override["targets"] as Dictionary)[ok]
	return out


## True when a successful breakthrough roll leaving [param from_realm_idx] must hand off to a tribulation
static func should_trigger(gd: GameData, from_realm_idx: int, session_enabled: Variant = null) -> bool:
	var on: bool = bool(session_enabled) if session_enabled != null else is_enabled(gd)
	return on and not step_for(gd, from_realm_idx).is_empty()


## Returns all boss records from tribulation_bosses.json serving [param step_id].
static func bosses_for_step(gd: GameData, step_id: String) -> Array:
	var out: Array = []
	var data: Dictionary = gd.file(BOSSES_FILE)
	for b in data.get("bosses", []):
		if b is Dictionary and Array(b.get("steps", [])).has(step_id):
			out.append(b)
	return out


## Formulas A: wave pool ramp multiplier w_k = pool_ramp ^ (k - 1) for 1-based wave [param k].
static func wave_multiplier(pool_ramp: float, k: int) -> float:
	return pow(pool_ramp, float(maxi(0, k - 1)))


## Formulas A (AC-TK-60, AC-TK-61): effective boss pool multiplier m_eff = min(m_cap, boss_pool_mult * w_k).
static func effective_pool_mult(boss_pool_mult: float, pool_ramp: float, k: int, m_cap: float = 10.0) -> Dictionary:
	var raw: float = boss_pool_mult * wave_multiplier(pool_ramp, k)
	var capped: bool = raw > m_cap + EPS
	var m_eff: float = minf(m_cap, raw)
	return {"m_eff": m_eff, "capped": capped, "raw": raw}


## Formulas B (Rule 7, AC-TK-25..30, AC-TK-43): starting health and linh lực shares for the next wave.
static func carry_over_shares(
	health_end: float,
	health_max: float,
	qi_end: float,
	qi_max: float,
	rest_pulses: int,
	regen_base: float,
	regen_k: float,
	regen_bonus: float,
	double_ko_win: bool = false
) -> Dictionary:
	var h_eff: float = 1.0 if double_ko_win else health_end
	var h_next: float = clampf(h_eff / health_max, 0.0, 1.0) if health_max > 0.0 else 0.0
	var bonus: float = maxf(0.0, regen_bonus)
	var per_pulse: float = regen_base + (regen_k * log(1.0 + bonus / regen_k) if regen_k > 0.0 else bonus)
	var pulses: float = float(maxi(0, rest_pulses))
	var qi_rec: float = minf(qi_max, maxf(0.0, qi_end) + pulses * qi_max * per_pulse)
	var q_next: float = clampf(qi_rec / qi_max, 0.0, 1.0) if qi_max > 0.0 else 0.0
	return {"h_next": h_next, "q_next": q_next}


## Formulas C (AC-TK-62): breakthrough roll target from measured edge survival [param p_t_ref]
## and overall step crossing target [param overall_target] (default 0.20 for Deity Transformation).
static func roll_target(p_t_ref: float, overall_target: float = 0.20) -> float:
	var tgt: float = maxf(0.0, overall_target)
	return tgt / maxf(p_t_ref, tgt) if tgt > 0.0 else 0.0


## Formulas C (AC-TK-63, AC-TK-64): wave_loss pre-check estimate.
static func wave_loss_estimate(f_boss: float, f_player: float, wave_count: int, pool_ramp: float) -> Dictionary:
	var r_b: float = f_boss / f_player if f_player > 0.0 else 0.0
	var losses: Array[float] = []
	var total: float = 0.0
	for k in range(1, maxi(0, wave_count) + 1):
		var lk: float = r_b * wave_multiplier(pool_ramp, k)
		losses.append(lk)
		total += lk
	return {"r_b": r_b, "losses": losses, "total_loss": total, "fails": total > 1.0}


## Rule 4 (AC-TK-17, AC-TK-21): canonical FNV-1a 32-bit hash of the compiled [param profile] and [param prep].
static func setup_hash(profile: FighterProfile, prep: Dictionary = {}) -> int:
	var parts: PackedStringArray = []
	if profile != null:
		parts.append(
			(
				"r=%d;sm=%.6f;m=%.6f;nb=%.6f;nq=%.6f"
				% [profile.realm, profile.stage_mult, profile.m, profile.n_body, profile.n_qi]
			)
		)
		parts.append(
			(
				"w=%.6f,%.6f,%.6f,%.6f;b=%.6f,%.6f,%.6f,%.6f"
				% [
					profile.ward_pts,
					profile.ward_layer,
					profile.drain,
					profile.block,
					profile.body_pts,
					profile.body_block,
					profile.bs_mult,
					profile.body_shield
				]
			)
		)
		parts.append(
			(
				"c=%.6f,%.6f,%.6f,%.6f;rg=%.6f,%.6f,%.6f,%.6f,%.6f"
				% [
					profile.crit,
					profile.crit_mult,
					profile.evade,
					profile.acc,
					profile.regen_bonus,
					profile.hregen,
					profile.healing,
					profile.cost_red,
					profile.reserved
				]
			)
		)
		parts.append(
			(
				"ds=%.6f;sr=%.6f;xs=%.6f;tm=%.6f;tr=%.6f"
				% [profile.divine_sense, profile.soul_res, profile.x_soul, profile.tam_ma, profile.timer_resist]
			)
		)
		parts.append("res=" + _canonical(profile.resist))
		parts.append("pur=" + _canonical(profile.purity))
		parts.append("pill=" + _canonical(profile.pill))
		var art_parts: PackedStringArray = []
		for a in profile.arts:
			art_parts.append(
				"%s:%.4f:%.4f:%.4f:%s:%s:%.4f" % [str(a.id), a.c, a.cd, a.cost, str(a.element), str(a.dtype), a.escape]
			)
		parts.append("arts=[" + ",".join(art_parts) + "]")
		parts.append("feeds=" + _canonical(profile.feeds))
		var eff_ids: PackedStringArray = []
		for e in profile.effects:
			eff_ids.append(e.id)
		parts.append("eff=[" + ",".join(eff_ids) + "]")
		var ward_ids: PackedStringArray = []
		for w in profile.wards:
			ward_ids.append("%s:%d:%.4f" % [w.id, int(w.model), w.block])
		parts.append("xwards=[" + ",".join(ward_ids) + "]")
		var sh_parts: PackedStringArray = []
		for sh in profile.shields:
			sh_parts.append("%.4f:%d" % [sh.size, sh.pieces])
		parts.append("sh=[" + ",".join(sh_parts) + "]")
	else:
		parts.append("profile=null")
	parts.append("prep=" + _canonical(prep))
	return RngUtils.stable_hash("|".join(parts))


## Rule 4 (AC-TK-16, AC-TK-17, AC-TK-21): deterministic tribulation id derived from world seed,
static func tribulation_id(world_seed: int, char_id: String, step_id: String, abs_season: int, setup_h: int) -> int:
	return RngUtils.stable_hash("tk:%d:%s:%s:%d:%d" % [world_seed, char_id, step_id, abs_season, setup_h])


## Rule 11 (AC-TK-19): deterministic per-wave fight seed derived from [param tk_id] and 1-based [param wave_k].
static func wave_seed(tk_id: int, wave_k: int) -> int:
	return RngUtils.stable_hash("tk_wave:%d:%d" % [tk_id, wave_k])


## Rule 11 / Talismans AC-TL-15 (ADR-0002, AC-TK-20): deterministic seed for the isolated post-run
static func talisman_keep_seed(world_seed: int, tk_id: int) -> int:
	return RngUtils.stable_hash("talisman_keep:%d:%d" % [world_seed, tk_id])


## Creates a dedicated local [RandomNumberGenerator] seeded for post-run Heavenly Tribulation
static func talisman_keep_rng(world_seed: int, tk_id: int) -> RandomNumberGenerator:
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = talisman_keep_seed(world_seed, tk_id)
	return local_rng


## Rules 4 & 11 (AC-TK-13..15, AC-TK-20): draws [param wave_count] distinct bosses from [param pool],
static func draw_waves(pool: Array, wave_count: int, tk_id: int) -> Array:
	var drawn: Array = []
	if pool.is_empty() or wave_count <= 0:
		return drawn
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = tk_id
	var remaining: Array = pool.duplicate()
	var count: int = mini(wave_count, remaining.size())
	for _i in count:
		var weights: Array = []
		for rec in remaining:
			weights.append(float(rec.get("weight", 0.0)))
		var idx: int = RngUtils.weighted_index(local_rng, weights)
		if idx < 0:
			break
		drawn.append(remaining[idx])
		remaining.remove_at(idx)
	return drawn


## Draws [param wave_count] distinct bosses for [param step]. When [code]step.wave_slots[/code] is true
## (such as the 4-wave Lv 110 Ascension tribulation), wave [code]k[/code] draws deterministically from
## bosses assigned to [code]wave_slot == k[/code] while preserving boss secrecy across candidates;
## otherwise delegates byte-identically to [method draw_waves].
static func draw_waves_for_step(step: Dictionary, pool: Array, wave_count: int, tk_id: int) -> Array:
	if not bool(step.get("wave_slots", false)):
		return draw_waves(pool, wave_count, tk_id)
	var drawn: Array = []
	if pool.is_empty() or wave_count <= 0:
		return drawn
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = tk_id
	var remaining: Array = pool.duplicate()
	var count: int = mini(wave_count, remaining.size())
	for wave_idx in count:
		var slot_k: int = wave_idx + 1
		var candidates: Array = []
		var cand_rem_indices: Array[int] = []
		for ri in remaining.size():
			var rec: Variant = remaining[ri]
			if rec is Dictionary and int((rec as Dictionary).get("wave_slot", 0)) == slot_k:
				candidates.append(rec)
				cand_rem_indices.append(ri)
		if candidates.is_empty():
			for ri in remaining.size():
				candidates.append(remaining[ri])
				cand_rem_indices.append(ri)
		var weights: Array = []
		for rec in candidates:
			weights.append(float(rec.get("weight", 0.0)))
		var pick: int = RngUtils.weighted_index(local_rng, weights)
		if pick < 0:
			break
		drawn.append(candidates[pick])
		remaining.remove_at(cand_rem_indices[pick])
	return drawn


## Rule 8 (AC-TK-81): true if [param profile] has any slotted escape art.
static func has_escape_art(profile: FighterProfile) -> bool:
	if profile == null:
		return false
	for a in profile.arts:
		if a.escape > 0.0:
			return true
	return false


## Pre-flight read-only loadout inspector & omen checklist for Heavenly Tribulation (Codex GP01, Council P2-8).
## Keeps [code]no_heal: true[/code] intact inside every wave and surfaces every equipped art, effect,
## passive, or Combat Belt pill whose healing, health regeneration, or life leech will be suppressed,
## alongside clear HP carry vs. Qi recovery notes and a boss-secret omen checklist.
static func inspect_loadout_warnings(
	c: Character,
	world_db: WorldDB,
	gd: GameData,
	step_key: String = "",
	sheet: StatSheet = null,
	fight_prep: Dictionary = {},
	profile: FighterProfile = null,
	session_enabled: Variant = null,
	sanctuary_prep_mult: float = 1.0
) -> Dictionary:
	var step: Dictionary = {}
	if gd != null:
		if step_key != "":
			step = step_by_id(gd, step_key)
		elif c != null:
			if CultivationRules.is_capped(c, gd):
				step = ascension_step(gd)
			else:
				step = step_for(gd, c.realm_index)
	var step_id: String = str(step.get("id", step_key))
	var enabled: bool = bool(session_enabled) if session_enabled != null else (is_enabled(gd) if gd != null else true)
	var eff_rules: Dictionary = effective_step_rules(gd, step, enabled, sanctuary_prep_mult)
	var wave_count: int = int(eff_rules.wave_count)
	var rest_pulses: int = int(eff_rules.rest_pulses)
	var base_rest_pulses: int = int(eff_rules.base_rest_pulses)
	var bonus_rest_pulses: int = int(eff_rules.bonus_rest_pulses)
	var eff_sheet: StatSheet = sheet
	if eff_sheet == null and c != null and gd != null:
		eff_sheet = StatSheet.build(c, gd, world_db, null)
	var eff_prof: FighterProfile = profile
	if eff_prof == null and c != null and gd != null:
		eff_prof = FighterCompiler.compile(c, gd, world_db, eff_sheet, [], [], fight_prep)
		if eff_prof != null and world_db != null:
			Diagrams.compile_read(gd, world_db, c, eff_prof, eff_sheet)
	var suppressed: Array = []
	var seen_keys: Dictionary = {}
	_collect_suppressed_arts(eff_prof, gd, suppressed, seen_keys)
	_collect_suppressed_effects(eff_prof, gd, suppressed, seen_keys)
	_collect_suppressed_passives(eff_prof, eff_sheet, suppressed, seen_keys)
	_collect_suppressed_pills(c, world_db, gd, fight_prep, suppressed, seen_keys)
	var escape_art_ids: Array[String] = []
	if eff_prof != null:
		for a in eff_prof.arts:
			if a.escape > 0.0:
				escape_art_ids.append(str(a.id))
	var has_escape: bool = not escape_art_ids.is_empty()
	var escape_warning: String = (
		"Escape arts cannot flee a Heavenly Tribulation — fleeing fails the tribulation."
		if has_escape
		else ""
	)
	var hp_carry_note := {
		"in_wave_heal_suppressed": enabled,
		"between_wave_hp_carries": enabled,
		"between_wave_hp_restored": false,
		"text": (
			"In-wave healing, health regeneration, and life leech are suppressed (no_heal); remaining HP carries directly into the next wave with no HP restored between waves."
			if enabled
			else str(eff_rules.disabled_note)
		),
	}
	var qi_text: String = str(eff_rules.disabled_note)
	if enabled:
		if bonus_rest_pulses > 0:
			qi_text = (
				"Spiritual Power (Qi) recovery, Qi-restore arts/pills, shields, and wards work normally in-wave, and Qi recovers for %d rest pulses between waves (%d base +%d Sanctuary prep)."
				% [rest_pulses, base_rest_pulses, bonus_rest_pulses]
			)
		else:
			qi_text = (
				"Spiritual Power (Qi) recovery, Qi-restore arts/pills, shields, and wards work normally in-wave, and Qi recovers for %d rest pulses between waves."
				% rest_pulses
			)
	var qi_recovery_note := {
		"in_wave_qi_recovery_works": true,
		"between_wave_qi_restores": enabled,
		"rest_pulses": rest_pulses,
		"base_rest_pulses": base_rest_pulses,
		"bonus_rest_pulses": bonus_rest_pulses,
		"text": qi_text,
	}
	var dao_tam_val: float = 0.0
	var tam_ma_val: float = 0.0
	if c != null:
		dao_tam_val = (
			eff_sheet.effective("dao_tam", c)
			if eff_sheet != null
			else float(c.thien_phu.get("dao_tam", 0.0))
		)
		tam_ma_val = c.tam_ma
	elif eff_prof != null:
		dao_tam_val = float(eff_prof.life.get("dao_tam", 0.0))
		tam_ma_val = eff_prof.tam_ma
	var thresh: Dictionary = step_dao_tam_thresholds(step)
	var dt_safe: float = float(thresh.safe)
	var dt_danger: float = float(thresh.danger)
	var tm_warn: float = float(thresh.tam_ma_warn)
	var tm_danger: float = tm_warn * 1.6
	var dt_is_fragile: bool = dao_tam_val < dt_danger
	var tm_is_fragile: bool = tam_ma_val >= tm_danger
	var dt_is_caution: bool = dao_tam_val < dt_safe
	var tm_is_caution: bool = tam_ma_val >= tm_warn
	var band: String = "steady"
	var band_summary: String = ""
	if dt_is_fragile or tm_is_fragile:
		band = "fragile"
		var heading_parts: PackedStringArray = []
		var detail_parts: PackedStringArray = []
		if dt_is_fragile:
			heading_parts.append("Fragile Dao Heart")
			detail_parts.append("Dao Heart %.0f < %.0f danger threshold (%.0f target)" % [dao_tam_val, dt_danger, dt_safe])
		elif dt_is_caution:
			heading_parts.append("Borderline Dao Heart")
			detail_parts.append("Dao Heart %.0f < %.0f target" % [dao_tam_val, dt_safe])
		if tm_is_fragile:
			heading_parts.append("Severe Heart Demon")
			detail_parts.append("Heart Demon %.0f >= %.0f severe threshold" % [tam_ma_val, tm_danger])
		elif tm_is_caution:
			heading_parts.append("Elevated Heart Demon")
			detail_parts.append("Heart Demon %.0f >= %.0f warning threshold" % [tam_ma_val, tm_warn])
		band_summary = (
			"%s (%s) — Soul / Heart-Demon waves will hit sharply harder."
			% [" / ".join(heading_parts), ", ".join(detail_parts)]
		)
	elif dt_is_caution or tm_is_caution:
		band = "caution"
		var c_heading: PackedStringArray = []
		var c_detail: PackedStringArray = []
		if dt_is_caution:
			c_heading.append("Borderline Dao Heart")
			c_detail.append("Dao Heart %.0f < %.0f target" % [dao_tam_val, dt_safe])
		if tm_is_caution:
			c_heading.append("Elevated Heart Demon")
			c_detail.append("Heart Demon %.0f >= %.0f threshold" % [tam_ma_val, tm_warn])
		band_summary = (
			"%s (%s) — %s before attempting."
			% [
				" / ".join(c_heading),
				", ".join(c_detail),
				(
					"steady Dao Heart and calm Heart Demon"
					if (dt_is_caution and tm_is_caution)
					else ("steady Dao Heart" if dt_is_caution else "calm Heart Demon")
				),
			]
		)
	else:
		band = "steady"
		band_summary = (
			"Steady Dao Heart (%.0f >= %.0f) and calm Heart Demon (%.0f < %.0f) — Soul / Heart-Demon refraction active."
			% [dao_tam_val, dt_safe, tam_ma_val, tm_warn]
		)
	var dao_tam_readiness := {
		"dao_tam": dao_tam_val,
		"tam_ma": tam_ma_val,
		"dao_tam_target": dt_safe,
		"dao_tam_danger": dt_danger,
		"tam_ma_warn": tm_warn,
		"band": band,
		"heart_demon_risk": tm_is_caution,
		"summary": band_summary,
	}
	var wave_domains: Array = Array(eff_rules.wave_domains)
	var domain_labels: PackedStringArray = []
	for wd in wave_domains:
		if wd is Dictionary:
			domain_labels.append(str((wd as Dictionary).get("label", (wd as Dictionary).get("domain", ""))))
	var checks: Array = [
		{
			"id": "no_heal_loadout",
			"status": "info" if not enabled else ("warn" if not suppressed.is_empty() else "ok"),
			"label": "In-Wave Healing Suppressed (no_heal)",
			"detail": (
				str(eff_rules.disabled_note)
				if not enabled
				else (
					"%d equipped heal/regen/leech source(s) will be suppressed inside every wave; swap to wards, shields, cleanse, or Qi recovery."
					% suppressed.size()
					if not suppressed.is_empty()
					else "No healing, health-regen, or life-leech sources are wasted by no_heal."
				)
			),
		},
		{
			"id": "hp_carry_and_qi_rest",
			"status": "info",
			"label": "HP Carry & Qi Rest Pulses",
			"detail": (
				"%s %s" % [hp_carry_note.text, qi_recovery_note.text]
				if enabled
				else str(eff_rules.disabled_note)
			),
		},
		{
			"id": "dao_tam_vs_tam_ma",
			"status": "ok" if band == "steady" else ("warn" if band == "caution" else "danger"),
			"label": "Dao Heart vs Heart Demon",
			"detail": band_summary,
		},
		{
			"id": "escape_art",
			"status": "warn" if (enabled and has_escape) else "ok",
			"label": "Escape Art Check",
			"detail": (
				str(eff_rules.disabled_note)
				if not enabled
				else (escape_warning if has_escape else "No escape arts slotted.")
			),
		},
		{
			"id": "wave_domains",
			"status": "info",
			"label": "Tribulation Omens (%d Waves)" % wave_count,
			"detail": (
				str(eff_rules.disabled_note)
				if not enabled
				else (
					"Expected wave domains: %s (specific descending tribulation forms remain veiled until each wave begins)."
					% (", ".join(domain_labels) if not domain_labels.is_empty() else "Body, Qi, Soul")
				)
			),
		},
	]
	var omen_checklist := {
		"step_id": step_id,
		"step_name": str(step.get("name", "")),
		"tribulation_enabled": enabled,
		"wave_count": wave_count,
		"rest_pulses": rest_pulses,
		"wave_domains": wave_domains,
		"domain_labels": Array(domain_labels),
		"dao_tam_readiness": dao_tam_readiness,
		"has_escape_art": has_escape,
		"escape_art_ids": escape_art_ids,
		"escape_warning": escape_warning,
		"boss_secrecy_preserved": true,
		"checks": checks,
	}
	return {
		"step_id": step_id,
		"tribulation_enabled": enabled,
		"wave_count": wave_count,
		"rest_pulses": rest_pulses,
		"no_heal_active": enabled,
		"has_suppressed_heals": not suppressed.is_empty(),
		"suppressed_heal_count": suppressed.size(),
		"suppressed_heal_sources": suppressed,
		"hp_carry_note": hp_carry_note,
		"qi_recovery_note": qi_recovery_note,
		"has_escape_art": has_escape,
		"escape_art_ids": escape_art_ids,
		"escape_warning": escape_warning,
		"omen_checklist": omen_checklist,
		"boss_secrecy_preserved": true,
	}


## Public read-only Ascension preview entrypoint for Wave B [code]GameQuery.ascension_preview()[/code].
## Preserves boss secrecy (never discloses drawn boss IDs) and includes full [method inspect_loadout_warnings]
## and Great Project Sanctuary / Array prep multiplier telemetry via shared [method effective_step_rules].
static func ascension_preview(
	c: Character,
	world_db: WorldDB,
	gd: GameData,
	session_enabled: Variant = null,
	sheet: StatSheet = null,
	fight_prep: Dictionary = {},
	sanctuary_prep_mult: float = 1.0,
	profile: FighterProfile = null
) -> Dictionary:
	var step: Dictionary = ascension_step(gd) if gd != null else {}
	var enabled: bool = bool(session_enabled) if session_enabled != null else (is_enabled(gd) if gd != null else true)
	var eligible: bool = can_attempt_ascension(c, gd)
	var req_lvl: int = int(step.get("required_level", gd.ladder().level_cap if gd != null else 110))
	var eff: Dictionary = effective_step_rules(gd, step, enabled, sanctuary_prep_mult)
	var warnings: Dictionary = inspect_loadout_warnings(
		c, world_db, gd, ASCENSION_STEP_ID, sheet, fight_prep, profile, enabled, float(eff.sanctuary_prep_mult)
	)
	return {
		"eligible": eligible,
		"required_level": req_lvl,
		"current_level": c.level if c != null else 0,
		"tribulation_enabled": enabled,
		"requires_combat": bool(eff.requires_combat),
		"step_id": ASCENSION_STEP_ID,
		"step_name": str(step.get("name", "Cửu Thiên Phi Thăng Kiếp")),
		"step_lore": str(step.get("lore", "")),
		"from_realm": str(step.get("from_realm", "hoa_than")),
		"to_realm": str(step.get("to_realm", "ascension")),
		"wave_count": int(eff.wave_count),
		"rest_pulses": int(eff.rest_pulses),
		"base_rest_pulses": int(eff.base_rest_pulses),
		"bonus_rest_pulses": int(eff.bonus_rest_pulses),
		"wave_domains": Array(eff.wave_domains),
		"sanctuary_prep_mult": float(eff.sanctuary_prep_mult),
		"tempered_buff": Dictionary(eff.tempered_buff),
		"disabled_note": "" if enabled else str(eff.disabled_note),
		"loadout_warnings": warnings,
		"omen_checklist": warnings.get("omen_checklist", {}),
		"boss_secrecy_preserved": true,
	}


static func _add_suppressed_source(
	out: Array, seen: Dictionary, kind: String, category: String, id: String, label: String, detail: String
) -> void:
	var key: String = "%s:%s:%s" % [kind, category, id]
	if seen.has(key):
		return
	seen[key] = true
	out.append(
		{
			"kind": kind,
			"category": category,
			"id": id,
			"label": label,
			"detail": detail,
		}
	)


static func _collect_suppressed_arts(prof: FighterProfile, gd: GameData, out: Array, seen: Dictionary) -> void:
	if prof == null:
		return
	var lib_arts: Dictionary = gd.file("combat_library").get("arts", {}) if gd != null else {}
	for a in prof.arts:
		var aid: String = str(a.id)
		var is_heal_art: bool = a.heal > 0.0
		if not is_heal_art:
			for st in a.steps:
				if st is Dictionary and (float((st as Dictionary).get("heal", 0.0)) > 0.0 or float((st as Dictionary).get("c_heal", 0.0)) > 0.0):
					is_heal_art = true
					break
		if not is_heal_art:
			for mv in a.movements:
				if mv is Dictionary and _actions_contain_heal(Array((mv as Dictionary).get("do", []))):
					is_heal_art = true
					break
		if not is_heal_art:
			for t in a.tags_s:
				if str(t).to_lower() == "heal":
					is_heal_art = true
					break
		if is_heal_art:
			var rec: Dictionary = Dictionary(lib_arts.get(aid, {}))
			var lbl: String = str(rec.get("name", aid)) if not rec.is_empty() else aid
			_add_suppressed_source(
				out,
				seen,
				"art",
				"art_heal",
				aid,
				lbl,
				"Art healing is suppressed by no_heal inside every tribulation wave."
			)


static func _actions_contain_heal(actions: Array) -> bool:
	for act in actions:
		if act is EffectDef.ActionDef:
			var ad: EffectDef.ActionDef = act
			if ad.verb == "heal":
				return true
			if _actions_contain_heal(ad.then) or _actions_contain_heal(ad.otherwise):
				return true
		elif act is Dictionary:
			var d: Dictionary = act as Dictionary
			if d.has("heal"):
				return true
			if d.has("then") and _actions_contain_heal(Array(d.get("then", []))):
				return true
			if d.has("otherwise") and _actions_contain_heal(Array(d.get("otherwise", []))):
				return true
	return false


static func _scan_effect_actions(
	eff_id: String, actions: Array, gd: GameData, out: Array, seen: Dictionary
) -> void:
	for act in actions:
		if not (act is EffectDef.ActionDef):
			continue
		var ad: EffectDef.ActionDef = act
		if ad.verb == "heal":
			if eff_id.begins_with("combat_belt:"):
				var rid: String = eff_id.substr("combat_belt:".length()).split("#")[0]
				var rname: String = str(gd.recipe(rid).get("name", rid)) if gd != null and not gd.recipe(rid).is_empty() else rid
				_add_suppressed_source(
					out,
					seen,
					"pill",
					"pill_heal",
					rid,
					rname,
					"Armed Combat Belt healing pill is suppressed by no_heal inside every tribulation wave."
				)
			else:
				_add_suppressed_source(
					out,
					seen,
					"effect",
					"effect_heal",
					eff_id,
					eff_id,
					"Effect healing trigger is suppressed by no_heal inside every tribulation wave."
				)
		elif ad.verb == "burn_pill" and ad.arg is Dictionary:
			var belt_eff: String = str((ad.arg as Dictionary).get("belt_effect", "")).to_lower()
			if belt_eff == "heal_hp_pct":
				var rid2: String = (
					eff_id.substr("combat_belt:".length()).split("#")[0]
					if eff_id.begins_with("combat_belt:")
					else eff_id
				)
				var rname2: String = str(gd.recipe(rid2).get("name", rid2)) if gd != null and not gd.recipe(rid2).is_empty() else rid2
				_add_suppressed_source(
					out,
					seen,
					"pill",
					"pill_heal",
					rid2,
					rname2,
					"Armed Combat Belt healing pill is suppressed by no_heal inside every tribulation wave."
				)
		elif ad.verb == "mod" and ad.arg is Dictionary:
			var md: Dictionary = ad.arg as Dictionary
			if float(md.get("hregen", 0.0)) > 0.0 or float(md.get("hregen_inc", 0.0)) > 0.0:
				_add_suppressed_source(
					out,
					seen,
					"effect",
					"health_regen",
					eff_id,
					eff_id,
					"Effect health regeneration is suppressed by no_heal inside every tribulation wave."
				)
			if float(md.get("leech_hp", 0.0)) > 0.0 or float(md.get("leech_on_ticks", 0.0)) > 0.0:
				_add_suppressed_source(
					out,
					seen,
					"effect",
					"life_leech",
					eff_id,
					eff_id,
					"Effect life leech is suppressed by no_heal inside every tribulation wave."
				)
			if float(md.get("tick_to_heal", 0.0)) > 0.0:
				_add_suppressed_source(
					out,
					seen,
					"effect",
					"effect_heal",
					eff_id,
					eff_id,
					"Tick-to-heal conversion is suppressed by no_heal inside every tribulation wave."
				)
			if float(md.get("healing", 0.0)) > 0.0 or float(md.get("heal_taken", 0.0)) > 0.0:
				_add_suppressed_source(
					out,
					seen,
					"effect",
					"healing_bonus",
					eff_id,
					eff_id,
					"Healing modifier has no effect while no_heal suppresses all healing in-wave."
				)
		if not ad.then.is_empty():
			_scan_effect_actions(eff_id, ad.then, gd, out, seen)
		if not ad.otherwise.is_empty():
			_scan_effect_actions(eff_id, ad.otherwise, gd, out, seen)


static func _collect_suppressed_effects(prof: FighterProfile, gd: GameData, out: Array, seen: Dictionary) -> void:
	if prof == null:
		return
	for eff in prof.effects:
		_scan_effect_actions(eff.id, eff.actions, gd, out, seen)
	for st_id in prof.states:
		var st_def: Variant = prof.states[st_id]
		if not (st_def is Dictionary):
			continue
		var mods: Variant = (st_def as Dictionary).get("mods", null)
		if not (mods is Dictionary):
			continue
		var md: Dictionary = mods as Dictionary
		var sid: String = "stance:" + str(st_id)
		if float(md.get("hregen", 0.0)) > 0.0 or float(md.get("hregen_inc", 0.0)) > 0.0:
			_add_suppressed_source(
				out, seen, "effect", "health_regen", sid, str(st_id),
				"Stance health regeneration is suppressed by no_heal inside every tribulation wave."
			)
		if float(md.get("leech_hp", 0.0)) > 0.0:
			_add_suppressed_source(
				out, seen, "effect", "life_leech", sid, str(st_id),
				"Stance life leech is suppressed by no_heal inside every tribulation wave."
			)
		if float(md.get("tick_to_heal", 0.0)) > 0.0:
			_add_suppressed_source(
				out, seen, "effect", "effect_heal", sid, str(st_id),
				"Stance tick-to-heal is suppressed by no_heal inside every tribulation wave."
			)


static func _collect_suppressed_passives(
	prof: FighterProfile, sheet: StatSheet, out: Array, seen: Dictionary
) -> void:
	var covered_hregen := false
	var covered_leech := false
	var covered_healing := false
	if sheet != null:
		for stat_key in HEAL_SUPPRESSED_STATS:
			if sheet.total(stat_key) <= 0.0:
				continue
			var cat: String = "healing_bonus"
			var detail: String = "Healing bonus passive provides no benefit under no_heal."
			if stat_key == "health_regen_pct" or stat_key == "health_regen_inc_pct":
				cat = "health_regen"
				detail = "Health regeneration passive is suppressed by no_heal inside every tribulation wave."
				covered_hregen = true
			elif stat_key == "leech_health_pct":
				cat = "life_leech"
				detail = "Life leech passive is suppressed by no_heal inside every tribulation wave."
				covered_leech = true
			else:
				covered_healing = true
			var srcs: Array = sheet.sources(stat_key)
			if srcs.is_empty():
				_add_suppressed_source(out, seen, "passive", cat, stat_key, stat_key, detail)
			else:
				for m in srcs:
					if m is Dictionary and float((m as Dictionary).get("value", 0.0)) > 0.0:
						var src_lbl: String = str((m as Dictionary).get("source", stat_key))
						_add_suppressed_source(
							out, seen, "passive", cat, "%s:%s" % [stat_key, src_lbl], src_lbl, detail
						)
	if prof != null:
		if prof.hregen > 0.0 and not covered_hregen:
			_add_suppressed_source(
				out, seen, "passive", "health_regen", "profile:hregen", "Health Regeneration",
				"Passive health regeneration (%.2f%%/pulse) is suppressed by no_heal." % (prof.hregen * 100.0)
			)
		if prof.leech_hp > 0.0 and not covered_leech:
			_add_suppressed_source(
				out, seen, "passive", "life_leech", "profile:leech_hp", "Life Leech",
				"Passive life leech (%.1f%%) is suppressed by no_heal." % (prof.leech_hp * 100.0)
			)
		if prof.healing > 0.0 and not covered_healing:
			_add_suppressed_source(
				out, seen, "passive", "healing_bonus", "profile:healing", "Healing Bonus",
				"Passive healing bonus (+%.1f%%) provides no benefit under no_heal." % (prof.healing * 100.0)
			)


static func _collect_suppressed_pills(
	c: Character, world_db: WorldDB, gd: GameData, fight_prep: Dictionary, out: Array, seen: Dictionary
) -> void:
	if gd == null or fight_prep.is_empty():
		return
	var entries: Array = []
	var raw_multi: Variant = fight_prep.get("combat_belt_pills", null)
	if raw_multi is Array:
		for e in raw_multi as Array:
			if e is Dictionary:
				entries.append(e)
	var raw_single: Variant = fight_prep.get("combat_belt_pill", null)
	if raw_single is Dictionary and not (raw_single as Dictionary).is_empty():
		entries.append(raw_single)
	for raw_bp in entries:
		var bp: Dictionary = raw_bp as Dictionary
		var rid: String = str(bp.get("recipe_id", bp.get("template", ""))).strip_edges()
		var item_id: String = str(bp.get("item_id", "")).strip_edges()
		var pname: String = ""
		if rid == "" and item_id != "" and world_db != null:
			var it: Dictionary = world_db.peek_record("items", item_id)
			if not it.is_empty() and (c == null or str(it.get("owner_id", "")) == c.id):
				rid = str(it.get("template", ""))
				pname = str(it.get("name", ""))
		if rid == "":
			continue
		var cb: Dictionary = FighterCompiler.combat_belt_recipe_spec(gd, rid)
		if str(cb.get("effect", "")).strip_edges().to_lower() == "heal_hp_pct":
			if pname == "":
				var rdef: Dictionary = gd.recipe(rid)
				pname = str(rdef.get("name", rid))
			_add_suppressed_source(
				out,
				seen,
				"pill",
				"pill_heal",
				rid,
				pname,
				"Armed Combat Belt healing pill is suppressed by no_heal; swap to Qi-restore, Cleanse, or Soul-Shield pills."
			)


## Formulas E (AC-TK-79): computes total W cost of [param mods] against [param weights].
static func buff_weight_cost(mods: Array, weights: Dictionary) -> Dictionary:
	var total_w: float = 0.0
	var unknown: PackedStringArray = []
	var negative: PackedStringArray = []
	for m in mods:
		if not (m is Dictionary):
			continue
		var stat: String = str(m.get("stat", ""))
		var val: float = float(m.get("value", 0.0))
		if val < 0.0:
			negative.append(stat)
		if not weights.has(stat) or float(weights[stat]) <= 0.0:
			unknown.append(stat)
		else:
			total_w += val * float(weights[stat])
	return {"total_w": total_w, "unknown_keys": unknown, "negative_keys": negative}


## Alias for [method lint] validating tribulation rules and boss pool data (AC-TK-68..79).
static func validate(
	gd: GameData, rules_override: Dictionary = {}, bosses_override: Variant = null
) -> PackedStringArray:
	return lint(gd, rules_override, bosses_override)


## Formulas D & E data linter (AC-TK-68..79). Validates rules, tempered buffs, and boss pool records.
static func lint(gd: GameData, rules_override: Dictionary = {}, bosses_override: Variant = null) -> PackedStringArray:
	var errors: PackedStringArray = []
	var rules: Dictionary = config(gd).duplicate(true)
	for k in rules_override:
		rules[k] = rules_override[k]
	var bosses: Array = bosses_override if bosses_override is Array else Array(gd.file(BOSSES_FILE).get("bosses", []))
	var wave_count: int = int(rules.get("wave_count", 3))
	var pool_ramp: float = float(rules.get("pool_ramp", 1.5))
	var bm_max: float = float(rules.get("bm_max", 1.5))
	var m_cap: float = float(rules.get("m_cap", 10.0))
	var band_min: float = float(rules.get("band_min", 0.10))
	var band_max: float = float(rules.get("band_max", 0.35))
	var stall_time: float = float(rules.get("stall_time", 60.0))
	var soul_share_max: float = float(rules.get("soul_share_max", 0.50))
	var kind_share_max: float = float(rules.get("kind_share_max", 0.50))
	var weights: Dictionary = rules.get("stat_power_weights", {})
	var steps: Array = Array(rules.get("tribulation_steps", []))
	# Global ramp & multiplier bounds (AC-TK-68, AC-TK-69)
	if pool_ramp < 1.0 - EPS:
		errors.append("ramp: pool_ramp %.4f must be >= 1.0" % pool_ramp)
	if bm_max < 1.0 - EPS:
		errors.append("multiplier: bm_max %.4f must be >= 1.0" % bm_max)
	if bm_max > pool_ramp + EPS:
		errors.append("multiplier: bm_max %.4f exceeds pool_ramp %.4f" % [bm_max, pool_ramp])
	if wave_count < 1:
		errors.append("ramp: wave_count %d must be >= 1" % wave_count)
	elif bm_max * wave_multiplier(pool_ramp, wave_count) > m_cap + EPS:
		errors.append(
			(
				"ramp: bm_max * pool_ramp^(wave_count-1) = %.6f exceeds m_cap %.4f"
				% [bm_max * wave_multiplier(pool_ramp, wave_count), m_cap]
			)
		)
	var k_const: CombatConstants = CombatConstants.from_game_data(gd)
	var rarity_cfg: Dictionary = gd.file("items_rarity")
	var rarity_max: int = int(rarity_cfg.get("rarity_max", 6))
	var kind_offset: Dictionary = rarity_cfg.get("kind_offset", {})
	var max_realm_idx: int = maxi(0, gd.realms().size() - 1) if not gd.realms().is_empty() else 4
	for step in steps:
		if not (step is Dictionary):
			errors.append("step: entry is not a Dictionary")
			continue
		var step_id: String = str(step.get("id", ""))
		var s_ramp: float = step_pool_ramp(rules, step, rules_override)
		var s_bm_max: float = step_bm_max(rules, step, rules_override)
		var s_buff_w: float = step_tempered_buff_w(rules, step, rules_override)
		var s_pool_target: int = step_pool_target(rules, step, rules_override)
		var s_ref: Dictionary = step_baseline_ref(rules, step, rules_override)
		var s_ref_off: float = float(s_ref.get("off", 1500.0))
		var s_ref_ehp: float = float(s_ref.get("ehp", 9400.0))
		var s_ref_f: float = s_ref_off * s_ref_ehp
		var step_waves: int = (
			int(rules_override["wave_count"])
			if rules_override.has("wave_count")
			else int(step.get("wave_count", wave_count))
		)
		if s_ramp < 1.0 - EPS:
			errors.append("step %s ramp: pool_ramp %.4f must be >= 1.0" % [step_id, s_ramp])
		if s_bm_max < 1.0 - EPS:
			errors.append("step %s multiplier: bm_max %.4f must be >= 1.0" % [step_id, s_bm_max])
		if s_bm_max > s_ramp + EPS:
			errors.append("step %s multiplier: bm_max %.4f exceeds pool_ramp %.4f" % [step_id, s_bm_max, s_ramp])
		if s_ref_off <= 0.0 or s_ref_ehp <= 0.0:
			errors.append("step %s baseline_ref: off %.4f and ehp %.4f must be > 0" % [step_id, s_ref_off, s_ref_ehp])
		if s_buff_w <= 0.0:
			errors.append("step %s tempered_buff_w: %.4f must be > 0" % [step_id, s_buff_w])
		if step_waves < 1:
			errors.append("step %s: wave_count %d must be >= 1" % [step_id, step_waves])
		elif s_bm_max * wave_multiplier(s_ramp, step_waves) > m_cap + EPS:
			errors.append(
				(
					"step %s ramp: bm_max * pool_ramp^(%d-1) = %.6f exceeds m_cap %.4f"
					% [step_id, step_waves, s_bm_max * wave_multiplier(s_ramp, step_waves), m_cap]
				)
			)
		# Tempered buff W budget (Formulas E, AC-TK-79)
		var buff: Dictionary = step.get("tempered_buff", {})
		var mods: Array = Array(buff.get("mods", []))
		var cost: Dictionary = buff_weight_cost(mods, weights)
		for uk in cost.unknown_keys:
			errors.append("step %s tempered_buff: unknown stat weight for '%s'" % [step_id, uk])
		for nk in cost.negative_keys:
			errors.append("step %s tempered_buff: negative amount for '%s'" % [step_id, nk])
		if float(cost.total_w) > s_buff_w + EPS:
			errors.append(
				(
					"step %s tempered_buff: total %.4f W exceeds budget %.4f W"
					% [step_id, float(cost.total_w), s_buff_w]
				)
			)
		# Step pool coverage (Rule 12, AC-TK-76, AC-TK-77)
		var step_pool: Array = []
		for b in bosses:
			if b is Dictionary and Array(b.get("steps", [])).has(step_id):
				step_pool.append(b)
		if step_pool.size() < step_waves:
			errors.append(
				"step %s coverage: pool size %d is below wave_count %d" % [step_id, step_pool.size(), step_waves]
			)
		if bool(step.get("wave_slots", false)):
			for slot_k in range(1, maxi(0, step_waves) + 1):
				var has_slot := false
				for sb in step_pool:
					if sb is Dictionary and int((sb as Dictionary).get("wave_slot", 0)) == slot_k:
						has_slot = true
						break
				if not has_slot:
					errors.append("step %s coverage: missing boss for wave_slot %d" % [step_id, slot_k])
		var kind_counts := {"body": 0, "qi": 0, "soul": 0}
		var kind_weights := {"body": 0.0, "qi": 0.0, "soul": 0.0}
		var total_weight: float = 0.0
		var dest_realm: int = gd.realm_index(str(step.get("to_realm", "hoa_than")))
		if dest_realm < 0:
			dest_realm = max_realm_idx
		for b in step_pool:
			var bid: String = str(b.get("id", "<unnamed>"))
			# Realm check (Rule 3 & 6, AC-TK-74): equiv_realm key forbidden with ANY value
			if b.has("equiv_realm"):
				errors.append("boss %s: equiv_realm key is forbidden (destination realm always applies)" % bid)
			# Weight check (AC-TK-75)
			var w: float = float(b.get("weight", 0.0))
			if w <= 0.0:
				errors.append("boss %s: weight %.4f must be > 0" % [bid, w])
			total_weight += maxf(0.0, w)
			# Multiplier check (AC-TK-68)
			var mult: float = float(b.get("boss_pool_mult", 1.0))
			if mult < 1.0 - EPS or mult > s_bm_max + EPS:
				errors.append("boss %s: boss_pool_mult %.4f outside [1.0, %.4f]" % [bid, mult, s_bm_max])
			# Power band check (AC-TK-70)
			var off_est: float = float(b.get("off_estimate", 0.0))
			var ehp_est: float = float(b.get("ehp_estimate", 0.0))
			var r_b: float = (off_est * ehp_est) / s_ref_f if s_ref_f > 0.0 else 0.0
			if r_b < band_min - EPS or r_b > band_max + EPS:
				errors.append("boss %s: power band r_b=%.5f outside [%.4f, %.4f]" % [bid, r_b, band_min, band_max])
			# Kill time check (AC-TK-71)
			var m_eff_last: float = float(effective_pool_mult(mult, s_ramp, step_waves, m_cap).m_eff)
			var kill_t: float = (ehp_est * m_eff_last) / s_ref_off if s_ref_off > 0.0 else INF
			if kill_t > stall_time + EPS:
				errors.append(
					"boss %s: last-wave kill time %.2f s exceeds stall_time %.2f s" % [bid, kill_t, stall_time]
				)
			# Soul share & main_kind coverage (AC-TK-72, AC-TK-77)
			var shares: Dictionary = b.get("off_shares", {}) if b.get("off_shares") is Dictionary else {}
			var soul_share: float = float(shares.get("soul", b.get("soul_share", 0.0)))
			if soul_share > soul_share_max + EPS:
				errors.append(
					"boss %s: soul share %.4f exceeds soul_share_max %.4f" % [bid, soul_share, soul_share_max]
				)
			var mk: String = str(b.get("main_kind", ""))
			if not (mk in THREAT_KINDS):
				errors.append("boss %s: main_kind '%s' must be one of body, qi, soul" % [bid, mk])
			else:
				kind_counts[mk] = int(kind_counts[mk]) + 1
				kind_weights[mk] = float(kind_weights[mk]) + maxf(0.0, w)
				if not shares.is_empty():
					var mk_share: float = float(shares.get(mk, -1.0))
					var max_share: float = maxf(
						float(shares.get("body", 0.0)),
						maxf(float(shares.get("qi", 0.0)), float(shares.get("soul", 0.0)))
					)
					if mk_share <= 0.0 or mk_share + EPS < max_share:
						errors.append(
							(
								"boss %s: main_kind '%s' (%.4f) is not largest offence share (%.4f)"
								% [bid, mk, mk_share, max_share]
							)
						)
			# Arts lint (AC-TK-73)
			_lint_boss_arts(b, bid, dest_realm, gd, k_const, errors)
			# Reward bounds (AC-TK-78)
			_lint_boss_reward(b, bid, gd, rarity_max, kind_offset, max_realm_idx, errors)
		for tk in THREAT_KINDS:
			if int(kind_counts[tk]) < 1:
				errors.append("step %s coverage: missing boss with main_kind '%s'" % [step_id, tk])
		if step_pool.size() >= s_pool_target and total_weight > 0.0:
			for tk in THREAT_KINDS:
				var share: float = float(kind_weights[tk]) / total_weight
				if share > kind_share_max + EPS:
					errors.append(
						(
							"step %s coverage: main_kind '%s' weight share %.4f exceeds kind_share_max %.4f"
							% [step_id, tk, share, kind_share_max]
						)
					)
	return errors


static func _lint_boss_arts(
	b: Dictionary, bid: String, dest_realm: int, gd: GameData, k_const: CombatConstants, errors: PackedStringArray
) -> void:
	var has_build: bool = b.get("build") is Dictionary and not (b.build as Dictionary).is_empty()
	var raw_arts: Array = Array(b.build.get("arts", [])) if has_build else Array(b.get("arts", []))
	if raw_arts.size() < 2 or raw_arts.size() > 5:
		errors.append("boss %s: arts count %d must be 2..5" % [bid, raw_arts.size()])
		return
	var lib_arts: Dictionary = gd.file("combat_library").get("arts", {})
	var cd_min: float = k_const.cooldown_min if k_const.errors.is_empty() else 0.5
	for i in raw_arts.size():
		var a: Variant = raw_arts[i]
		if not (a is Dictionary):
			errors.append("boss %s.arts[%d]: art must be a Dictionary" % [bid, i])
			continue
		var ad: Dictionary = a
		if ad.has("lib"):
			var aid: String = str(ad.lib)
			if not lib_arts.has(aid):
				errors.append("boss %s.arts[%d]: library art '%s' not found" % [bid, i, aid])
				continue
			var src: Dictionary = lib_arts[aid]
			if float(ad.get("escape", src.get("escape", 0.0))) > 0.0:
				errors.append("boss %s.arts[%d]: escape art '%s' is forbidden on tribulation bosses" % [bid, i, aid])
			if float(ad.get("cooldown", src.get("cooldown", 1.0))) < cd_min - EPS:
				errors.append("boss %s.arts[%d]: cooldown below cooldown_min %.2f" % [bid, i, cd_min])
		else:
			if float(ad.get("escape", 0.0)) > 0.0:
				errors.append("boss %s.arts[%d]: escape art is forbidden on tribulation bosses" % [bid, i])
			if ad.has("cooldown") and float(ad.cooldown) < cd_min - EPS:
				errors.append(
					"boss %s.arts[%d]: cooldown %.3f below cooldown_min %.2f" % [bid, i, float(ad.cooldown), cd_min]
				)
			if float(ad.get("c_art", 0.0)) < 0.0:
				errors.append("boss %s.arts[%d]: negative c_art" % [bid, i])
			if float(ad.get("cost_share", 0.0)) < 0.0 or float(ad.get("cost_share", 0.0)) > 1.0:
				errors.append("boss %s.arts[%d]: cost_share outside [0, 1]" % [bid, i])
			if float(ad.get("soul_part", 0.0)) > FighterProfileLoader.SOUL_PART_MAX + EPS:
				errors.append("boss %s.arts[%d]: soul_part exceeds %.2f" % [bid, i, FighterProfileLoader.SOUL_PART_MAX])
			if int(ad.get("charges", 1)) < 1:
				errors.append("boss %s.arts[%d]: charges must be >= 1" % [bid, i])
			var el: String = str(ad.get("element", ""))
			if not (el in CombatConstants.ELEMENTS):
				errors.append("boss %s.arts[%d]: unknown element '%s'" % [bid, i, el])
			var kind: String = str(ad.get("kind", "phys"))
			if not (kind in ["phys", "elem"]):
				errors.append("boss %s.arts[%d]: kind '%s' must be phys or elem" % [bid, i, kind])
	if has_build:
		var comp_errs: Array = []
		var prof: FighterProfile = TribulationRunner.compile_boss(b, dest_realm, 1.0, gd, comp_errs)
		for ce in comp_errs:
			errors.append("boss %s build: %s" % [bid, str(ce)])
		if prof != null:
			for art in prof.arts:
				if art.escape > 0.0:
					errors.append("boss %s: compiled escape art '%s' is forbidden" % [bid, str(art.id)])
				if art.cd < cd_min - EPS:
					errors.append(
						"boss %s: compiled art '%s' cooldown %.3f below min %.2f" % [bid, str(art.id), art.cd, cd_min]
					)


static func _lint_boss_reward(
	b: Dictionary,
	bid: String,
	gd: GameData,
	rarity_max: int,
	kind_offset: Dictionary,
	max_realm_idx: int,
	errors: PackedStringArray
) -> void:
	if not b.has("reward") or not (b.reward is Dictionary) or (b.reward as Dictionary).is_empty():
		errors.append("boss %s: missing reward" % bid)
		return
	var rew: Dictionary = b.reward
	var kind: String = str(rew.get("kind", ""))
	if kind == "" or (not kind_offset.is_empty() and not kind_offset.has(kind)):
		errors.append("boss %s reward: invalid kind '%s'" % [bid, kind])
	var rarity: int = int(rew.get("rarity", 0))
	if rarity < 1 or rarity > rarity_max:
		errors.append("boss %s reward: rarity %d outside 1..%d" % [bid, rarity, rarity_max])
	var qty: int = int(rew.get("qty", 1))
	if qty < 1:
		errors.append("boss %s reward: qty must be >= 1" % bid)
	elif (kind in NON_STACKABLE_REWARD_KINDS) and qty != 1:
		errors.append("boss %s reward: non-stackable kind '%s' must have qty == 1 (got %d)" % [bid, kind, qty])
	if rew.has("tier"):
		var t_val: int = int(rew.get("tier", -1))
		if t_val < 0 or t_val > max_realm_idx:
			errors.append("boss %s reward: tier %d outside 0..%d" % [bid, t_val, max_realm_idx])
	var tpl: String = str(rew.get("template", ""))
	if tpl == "":
		errors.append("boss %s reward: missing template" % bid)
		return
	if not _template_exists(gd, kind, tpl):
		errors.append("boss %s reward: unknown %s template '%s'" % [bid, kind, tpl])


static func _template_exists(gd: GameData, kind: String, tpl: String) -> bool:
	match kind:
		"material":
			return not gd.material(tpl).is_empty()
		"treasure":
			return not gd.treasure(tpl).is_empty()
		"herb":
			return not gd.herb(tpl).is_empty()
		"pill":
			return not gd.recipe(tpl).is_empty()
		"artifact":
			return not gd.artifact_base(tpl).is_empty() or not gd.named_item(tpl).is_empty()
		"talisman":
			for t in gd.file("crafting_talismans").get("talismans", []):
				if str(t.get("id", "")) == tpl:
					return true
			return false
		"cong_phap":
			var cp_doc: Dictionary = gd.file("items_cong_phap")
			var cp_list: Array = Array(cp_doc.get("templates", []))
			if cp_list.is_empty():
				cp_list = Array(cp_doc.get("techniques", []))
			for cp in cp_list:
				if cp is Dictionary and (str(cp.get("id", "")) == tpl or str(cp.get("tech_id", "")) == tpl):
					return true
			return false
	return false


static func _canonical(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "true" if v else "false"
		TYPE_INT:
			return str(v)
		TYPE_FLOAT:
			return "%.6f" % float(v)
		TYPE_STRING, TYPE_STRING_NAME:
			return '"%s"' % str(v)
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY:
			var arr_parts: PackedStringArray = []
			for item in v:
				arr_parts.append(_canonical(item))
			return "[" + ",".join(arr_parts) + "]"
		TYPE_DICTIONARY:
			var d: Dictionary = v
			var keys: Array = d.keys()
			keys.sort_custom(func(a, b): return str(a) < str(b))
			var dict_parts: PackedStringArray = []
			for k in keys:
				dict_parts.append("%s:%s" % [str(k), _canonical(d[k])])
			return "{" + ",".join(dict_parts) + "}"
	return str(v)
