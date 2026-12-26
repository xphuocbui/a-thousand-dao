//! Pure `GameData`-backed Heavenly Tribulation rule, wave-draw, boss-compile, and reward helpers.
//!
//! Mirrors `src/gameplay/tribulation/tribulation_rules.gd` and
//! `TribulationRunner.compile_boss` (`tribulation_runner.gd:6-36`).

use serde_json::{Map, Value};
use sim_core::{GodotPcg32, gmath};
use sim_data::{DataVal, GameData, TribulationBossDef};

use crate::compiler::compile_build_json;
use crate::compiler::constants::data_val_to_json;
use crate::compiler::library::LibraryData;
use crate::tribulation::stable_hash_32;
use crate::types::{Constants, Profile};

/// Parsed tribulation step descriptor from `tribulation_rules.json`.
#[derive(Debug, Clone, PartialEq)]
pub struct TribulationStepConfig {
    pub id: String,
    pub from_realm: String,
    pub to_realm: String,
    pub from_realm_index: i64,
    pub to_realm_index: i64,
    pub name: String,
    pub lore: String,
    pub wave_count: usize,
    pub pool_ramp: f64,
    pub bm_max: f64,
    pub m_cap: f64,
    pub rest_pulses: usize,
    pub sanctuary_rest_pulse_scale: f64,
    pub sanctuary_m_eff_floor: f64,
    pub is_ascension: bool,
    pub wave_slots: bool,
    pub required_level: i64,
    pub tempered_buff_source: String,
    pub tempered_buff_label: String,
    pub tempered_buff_mods: Vec<(String, f64)>,
}

impl Default for TribulationStepConfig {
    fn default() -> Self {
        Self {
            id: String::new(),
            from_realm: String::new(),
            to_realm: String::new(),
            from_realm_index: -1,
            to_realm_index: 0,
            name: "Heavenly Tribulation".to_owned(),
            lore: String::new(),
            wave_count: 3,
            pool_ramp: 1.5,
            bm_max: 1.5,
            m_cap: 10.0,
            rest_pulses: 8,
            sanctuary_rest_pulse_scale: 10.0,
            sanctuary_m_eff_floor: 0.5,
            is_ascension: false,
            wave_slots: false,
            required_level: 0,
            tempered_buff_source: "tribulation_tempered".to_owned(),
            tempered_buff_label: "Tribulation-Tempered".to_owned(),
            tempered_buff_mods: Vec::new(),
        }
    }
}

/// Computes bonus rest pulses granted by Sanctuary / Array preparation (`tribulation_rules.gd:237`).
#[must_use]
pub fn sanctuary_bonus_rest_pulses(sanctuary_prep_mult: f64, scale: f64) -> usize {
    let eff_sanc = sanctuary_prep_mult.max(1.0);
    let eff_scale = scale.max(0.0);
    if eff_sanc > 1.0 + 1e-9 && eff_scale > 0.0 {
        gmath::floori((eff_sanc - 1.0) * eff_scale + 1e-9).max(0) as usize
    } else {
        0
    }
}

/// Reward choice extracted from a cleared or previewed tribulation boss definition.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TribulationRewardChoice {
    pub reward_id: String,
    pub boss_id: String,
    pub kind: String,
    pub template: String,
    pub qty: u32,
    pub rarity: u32,
    pub quality: Option<i64>,
    pub age: Option<i64>,
    pub tier: Option<i64>,
    pub way_id: Option<String>,
    pub label: String,
    pub summary: String,
}

/// Returns `true` when Heavenly Tribulation is enabled in `tribulation_rules.json`.
#[must_use]
pub fn is_tribulation_enabled(gd: &GameData) -> bool {
    gd.tribulation_rules
        .config
        .get("tribulation_enabled")
        .and_then(DataVal::as_bool)
        .unwrap_or(true)
}

/// Resolves a realm slug (`"ket_dan"`, `"nguyen_anh"`, etc.) to its 0-based index in `gd.realms`.
#[must_use]
pub fn realm_slug_index(gd: &GameData, slug: &str) -> Option<i64> {
    gd.realms
        .iter()
        .enumerate()
        .find_map(|(i, (_, k, r))| (k == slug || r.id == slug).then_some(i as i64))
}

fn dv_i64(v: &DataVal) -> Option<i64> {
    v.as_i64().or_else(|| {
        v.as_f64()
            .filter(|&f| {
                f.is_finite()
                    && f.fract() == 0.0
                    && f >= i64::MIN as f64
                    && f < 9_223_372_036_854_775_808.0
            })
            .map(|f| f as i64)
    })
}

/// Returns the non-ascension tribulation step matching `from_realm_idx` (per `tribulation_rules.json`).
#[must_use]
pub fn step_for_realm(gd: &GameData, from_realm_idx: i64) -> Option<TribulationStepConfig> {
    let steps = gd
        .tribulation_rules
        .config
        .get("tribulation_steps")
        .and_then(DataVal::as_list)?;
    for raw in steps {
        let step_id = raw.get("id").and_then(DataVal::as_str).unwrap_or("");
        if raw.get("is_ascension").and_then(DataVal::as_bool) == Some(true)
            || step_id == "hoa_than_to_ascension"
        {
            continue;
        }
        let from_slug = raw
            .get("from_realm")
            .and_then(DataVal::as_str)
            .unwrap_or("");
        if realm_slug_index(gd, from_slug) == Some(from_realm_idx) {
            return Some(parse_step(gd, raw));
        }
    }
    None
}

/// Returns the tribulation step matching `step_id`.
#[must_use]
pub fn step_by_id(gd: &GameData, step_id: &str) -> Option<TribulationStepConfig> {
    let steps = gd
        .tribulation_rules
        .config
        .get("tribulation_steps")
        .and_then(DataVal::as_list)?;
    for raw in steps {
        if raw.get("id").and_then(DataVal::as_str) == Some(step_id) {
            return Some(parse_step(gd, raw));
        }
    }
    None
}

/// Returns all tribulation bosses in `gd.tribulation_bosses` assigned to `step_id`.
#[must_use]
pub fn bosses_for_step<'a>(gd: &'a GameData, step_id: &str) -> Vec<&'a TribulationBossDef> {
    let mut out = Vec::new();
    for (_, _, boss) in gd.tribulation_bosses.iter() {
        let matches = boss
            .fields
            .get("steps")
            .and_then(DataVal::as_list)
            .is_some_and(|list| list.iter().any(|v| v.as_str() == Some(step_id)));
        if matches {
            out.push(boss);
        }
    }
    out
}

/// Deterministic tribulation encounter ID matching `TribulationRules.tribulation_id`.
#[must_use]
pub fn compute_tribulation_id_with_setup(
    world_seed: i64,
    char_id: &str,
    step_id: &str,
    abs_season: i64,
    setup_h: i64,
) -> i64 {
    i64::from(stable_hash_32(&format!(
        "tk:{world_seed}:{char_id}:{step_id}:{abs_season}:{setup_h}"
    )))
}

/// Deterministic tribulation encounter ID (uses `setup_h = 0` when no prep hash is supplied).
#[must_use]
pub fn compute_tribulation_id(
    world_seed: i64,
    char_id: &str,
    step_id: &str,
    abs_season: i64,
) -> i64 {
    compute_tribulation_id_with_setup(world_seed, char_id, step_id, abs_season, 0)
}

/// Deterministically draws `wave_count` distinct bosses weighted by `boss.weight`
/// (unslotted; mirrors `TribulationRules.draw_waves`).
#[must_use]
pub fn draw_waves<'a>(
    pool: &[&'a TribulationBossDef],
    wave_count: usize,
    tribulation_id: i64,
) -> Vec<&'a TribulationBossDef> {
    draw_waves_slotted(pool, wave_count, tribulation_id, false)
}

/// Deterministically draws `wave_count` distinct bosses for `step`, honoring `step.wave_slots`
/// (e.g., 4-wave Ascension slot ordering; mirrors `TribulationRules.draw_waves_for_step`).
#[must_use]
pub fn draw_waves_for_step<'a>(
    step: &TribulationStepConfig,
    pool: &[&'a TribulationBossDef],
    wave_count: usize,
    tribulation_id: i64,
) -> Vec<&'a TribulationBossDef> {
    draw_waves_slotted(pool, wave_count, tribulation_id, step.wave_slots)
}

/// Deterministically draws `wave_count` distinct bosses, constraining wave `k` (1-based)
/// to bosses with `wave_slot == k` when `wave_slots` is `true` (e.g., 4-wave Ascension).
#[must_use]
pub fn draw_waves_slotted<'a>(
    pool: &[&'a TribulationBossDef],
    wave_count: usize,
    tribulation_id: i64,
    wave_slots: bool,
) -> Vec<&'a TribulationBossDef> {
    if pool.is_empty() || wave_count == 0 {
        return Vec::new();
    }
    let mut rem: Vec<&'a TribulationBossDef> = pool.to_vec();
    let mut rng = GodotPcg32::from_seed(tribulation_id as u64);
    let mut out = Vec::with_capacity(wave_count.min(rem.len()));
    for wave_idx in 0..wave_count {
        if rem.is_empty() {
            break;
        }
        let slot_k = (wave_idx + 1) as i64;
        let cand_indices: Vec<usize> = if wave_slots {
            let matching: Vec<usize> = rem
                .iter()
                .enumerate()
                .filter_map(|(i, b)| {
                    let bs = b.fields.get("wave_slot").and_then(dv_i64).unwrap_or(0);
                    (bs == slot_k).then_some(i)
                })
                .collect();
            if matching.is_empty() {
                (0..rem.len()).collect()
            } else {
                matching
            }
        } else {
            (0..rem.len()).collect()
        };
        let mut total_w = 0.0_f64;
        let mut last_pos: Option<usize> = None;
        let mut bad_w = false;
        for (pos, &i) in cand_indices.iter().enumerate() {
            let raw_w = rem[i].weight;
            if !raw_w.is_finite() {
                bad_w = true;
                break;
            }
            let w = raw_w.max(0.0);
            total_w += w;
            if w > 0.0 {
                last_pos = Some(pos);
            }
        }
        let (Some(fallback_pos), false) = (last_pos, bad_w) else {
            break;
        };
        if total_w <= 0.0 || !total_w.is_finite() {
            break;
        }
        let mut pick = f64::from(rng.randf()) * total_w;
        let mut hit = fallback_pos;
        for (pos, &i) in cand_indices.iter().enumerate() {
            pick -= rem[i].weight.max(0.0);
            if pick < 0.0 {
                hit = pos;
                break;
            }
        }
        let rem_idx = cand_indices[hit];
        out.push(rem.remove(rem_idx));
    }
    out
}

/// Compiles a `TribulationBossDef` from `tribulation_bosses.json` into a [`Profile`].
pub fn compile_tribulation_boss(
    boss: &TribulationBossDef,
    dest_realm: usize,
    m_eff: f64,
    k: &Constants,
    lib: &LibraryData,
) -> Result<Profile, String> {
    if !m_eff.is_finite() || m_eff <= 0.0 {
        return Err(format!(
            "boss {}: m_eff must be finite and > 0 (got {m_eff})",
            boss.id
        ));
    }
    let mut build_obj = match boss.fields.get("build").map(data_val_to_json) {
        Some(Value::Object(m)) => m,
        _ => Map::new(),
    };
    let mut resist_map: Vec<(String, f64)> = Vec::new();
    if let Some(Value::Object(rm)) = build_obj.remove("resist") {
        for (dk, dv) in rm {
            if let Some(v) = dv.as_f64() {
                resist_map.push((dk, v));
            }
        }
    }
    if let Some(DataVal::Map(rm)) = boss.fields.get("resist") {
        for (dk, dv) in rm.iter() {
            if let Some(v) = dv.as_f64() {
                if let Some((_, slot)) = resist_map.iter_mut().find(|(k_s, _)| k_s == dk) {
                    *slot = v;
                } else {
                    resist_map.push((dk.clone(), v));
                }
            }
        }
    }
    let max_r = k.max_realm().max(0) as usize;
    build_obj.insert("name".to_owned(), Value::String(boss.id.clone()));
    build_obj.insert(
        "realm".to_owned(),
        Value::from(dest_realm.min(max_r) as i64),
    );
    let n_body = build_obj
        .get("n_body")
        .and_then(Value::as_f64)
        .unwrap_or(1.0)
        * m_eff;
    let n_qi = build_obj.get("n_qi").and_then(Value::as_f64).unwrap_or(1.0) * m_eff;
    build_obj.insert("n_body".to_owned(), Value::from(n_body));
    build_obj.insert("n_qi".to_owned(), Value::from(n_qi));

    let mut prof = compile_build_json(k, lib, &Value::Object(build_obj))?;
    prof.boss = true;
    prof.id.clone_from(&boss.id);
    for (dk, val) in resist_map {
        let di = k
            .dt_names
            .iter()
            .position(|n| n == &dk)
            .ok_or_else(|| format!("boss {}: unknown resist dtype '{dk}'", boss.id))?;
        if di < prof.resist.len() {
            prof.resist[di] = val;
        }
    }
    Ok(prof)
}

/// Extracts real reward choices declared on the cleared/previewed tribulation bosses.
#[must_use]
pub fn reward_choices_from_bosses(bosses: &[&TribulationBossDef]) -> Vec<TribulationRewardChoice> {
    let mut out = Vec::new();
    let mut seen: Vec<String> = Vec::new();
    for b in bosses {
        let Some(rval) = b.fields.get("reward") else {
            continue;
        };
        let template = rval
            .get("template")
            .and_then(DataVal::as_str)
            .unwrap_or("")
            .to_owned();
        let kind = rval
            .get("kind")
            .and_then(DataVal::as_str)
            .unwrap_or("")
            .to_owned();
        let qty = rval.get("qty").and_then(dv_i64).unwrap_or(1).max(1) as u32;
        let rarity = rval.get("rarity").and_then(dv_i64).unwrap_or(1).max(0) as u32;
        let label = rval
            .get("label")
            .and_then(DataVal::as_str)
            .filter(|s| !s.is_empty())
            .unwrap_or(if template.is_empty() {
                "Tribulation Relic"
            } else {
                &template
            })
            .to_owned();
        let quality = rval.get("quality").and_then(dv_i64);
        let age = rval.get("age").and_then(dv_i64);
        let tier = rval.get("tier").and_then(dv_i64);
        let way_id = rval
            .get("way_id")
            .and_then(DataVal::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        let explicit_id = rval
            .get("id")
            .and_then(DataVal::as_str)
            .filter(|s| !s.is_empty());
        let reward_id = if let Some(id) = explicit_id {
            id.to_owned()
        } else if !template.is_empty() {
            format!("{kind}:{template}:{qty}:{rarity}")
        } else {
            format!("reward_{}", out.len())
        };
        if seen.contains(&reward_id) {
            continue;
        }
        seen.push(reward_id.clone());
        let boss_id = rval
            .get("boss_id")
            .and_then(DataVal::as_str)
            .filter(|s| !s.is_empty())
            .unwrap_or(&b.id)
            .to_owned();
        let summary = format!("{kind} x{qty} (rarity {rarity}) from {}", b.name);
        out.push(TribulationRewardChoice {
            reward_id,
            boss_id,
            kind,
            template,
            qty,
            rarity,
            quality,
            age,
            tier,
            way_id,
            label,
            summary,
        });
    }
    out
}

fn parse_step(gd: &GameData, raw: &DataVal) -> TribulationStepConfig {
    let cfg = &gd.tribulation_rules.config;
    let top_f = |k: &str, d: f64| cfg.get(k).and_then(DataVal::as_f64).unwrap_or(d);
    let step_f = |k: &str, d: f64| raw.get(k).and_then(DataVal::as_f64).unwrap_or(d);
    let step_id = raw
        .get("id")
        .and_then(DataVal::as_str)
        .unwrap_or("")
        .to_owned();
    let is_ascension = raw
        .get("is_ascension")
        .and_then(DataVal::as_bool)
        .unwrap_or(false)
        || step_id == "hoa_than_to_ascension";
    let from_realm = raw
        .get("from_realm")
        .and_then(DataVal::as_str)
        .unwrap_or("")
        .to_owned();
    let to_realm = raw
        .get("to_realm")
        .and_then(DataVal::as_str)
        .unwrap_or("")
        .to_owned();
    let from_realm_index = realm_slug_index(gd, &from_realm).unwrap_or(-1);
    let max_realm = gd.realms.len().saturating_sub(1) as i64;
    let to_realm_index = realm_slug_index(gd, &to_realm).unwrap_or_else(|| {
        if is_ascension {
            from_realm_index.clamp(0, max_realm)
        } else {
            (from_realm_index + 1).clamp(0, max_realm)
        }
    });
    let buff = raw.get("tempered_buff");
    let tempered_buff_source = buff
        .and_then(|b| b.get("source"))
        .and_then(DataVal::as_str)
        .unwrap_or("tribulation_tempered")
        .to_owned();
    let tempered_buff_label = buff
        .and_then(|b| b.get("label"))
        .and_then(DataVal::as_str)
        .unwrap_or("Tribulation-Tempered")
        .to_owned();
    let tempered_buff_mods = buff
        .and_then(|b| b.get("mods"))
        .and_then(DataVal::as_list)
        .map(|list| {
            list.iter()
                .filter_map(|m| {
                    let stat = m.get("stat").and_then(DataVal::as_str)?.to_owned();
                    let val = m.get("value").and_then(DataVal::as_f64)?;
                    (!stat.is_empty() && val != 0.0).then_some((stat, val))
                })
                .collect()
        })
        .unwrap_or_default();

    TribulationStepConfig {
        id: step_id,
        from_realm,
        to_realm,
        from_realm_index,
        to_realm_index,
        name: raw
            .get("name")
            .and_then(DataVal::as_str)
            .unwrap_or("Heavenly Tribulation")
            .to_owned(),
        lore: raw
            .get("lore")
            .and_then(DataVal::as_str)
            .unwrap_or("")
            .to_owned(),
        wave_count: step_f("wave_count", top_f("wave_count", 3.0)).max(1.0) as usize,
        pool_ramp: step_f("pool_ramp", top_f("pool_ramp", 1.5)),
        bm_max: step_f("bm_max", top_f("bm_max", 1.5)),
        m_cap: top_f("m_cap", 10.0),
        rest_pulses: step_f("rest_pulses", top_f("rest_pulses", 8.0)).max(0.0) as usize,
        sanctuary_rest_pulse_scale: top_f("sanctuary_rest_pulse_scale", 10.0).max(0.0),
        sanctuary_m_eff_floor: top_f("sanctuary_m_eff_floor", 0.5).max(0.0),
        is_ascension,
        wave_slots: raw
            .get("wave_slots")
            .and_then(DataVal::as_bool)
            .unwrap_or(false),
        required_level: raw.get("required_level").and_then(dv_i64).unwrap_or(0),
        tempered_buff_source,
        tempered_buff_label,
        tempered_buff_mods,
    }
}
