//! Cong Phap speed/harmony/beyond-realm math and typed Fate (perks, edge, tribulation)
//! builders for `CharacterView` (`T-031`), split from `character_extra.rs` (`<= 780` LOC).

use serde_json::Value;
use sim_api::{
    CharacterFateDto, CharacterFateEdgeDto, CharacterFatePerkDto, CharacterTribulationPreviewDto,
};
use sim_combat::tribulation_rules::{
    bosses_for_step, is_tribulation_enabled, step_by_id, step_for_realm,
};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::character::LinhCan;
use sim_rules::cultivation::cong_phap::{
    CongPhapConfig, TechniqueEntryView, avg_purity, efficiency_mult, harmony, main_entry_with_gd,
    usable,
};
use sim_state::SessionState;

use crate::views::fight::fight_compile::fight_compile_extra::resolve_tech_entry_with_gd;
use crate::views::{Lang, humanize_stat_or_art_label, len_u32};

/// Computes `(manual_speed_factor, harmony_mult, beyond_realm)` for one `CongPhapSlotDto`
/// with exact v1 `cong_phap.gd` / `sim-rules` parity (`T-031`, `RC-W5AR2-07`).
#[must_use]
pub(super) fn compute_cong_phap_slot_metrics(
    slot: &str,
    clean_tid: Option<&str>,
    person: &PersonRecord,
    gd: &GameData,
    lc: &LinhCan,
    cp_cfg: &CongPhapConfig,
) -> (Option<f64>, Option<f64>, Option<bool>) {
    let Some(tid) = clean_tid else {
        return (None, None, None);
    };
    let Some(entry) = resolve_tech_entry_with_gd(person, tid, gd) else {
        return (None, None, None);
    };
    let max_realm = tier_max_realm(cp_cfg, entry.tier);
    let beyond_realm = Some(person.realm_index > max_realm);
    let is_main_kind = entry.tech_kind == "main" || matches!(slot, "main" | "second");
    let manual_speed_factor = if is_main_kind {
        let speed = if usable(lc, &entry) {
            tech_one_speed(person, lc, &entry, cp_cfg)
        } else {
            0.0
        };
        Some(if speed.is_finite() { speed } else { 0.0 })
    } else {
        None
    };
    let harmony_mult = if !is_main_kind {
        let h = if entry.tech_kind == "secret" {
            let main_names: Vec<String> =
                main_entry_with_gd(person, lc, gd).map_or_else(Vec::new, |m| m.names);
            harmony(gd, cp_cfg, &entry.names, &main_names)
        } else {
            1.0
        };
        Some(if h.is_finite() { h } else { 1.0 })
    } else {
        None
    };
    (manual_speed_factor, harmony_mult, beyond_realm)
}

fn tier_max_realm(cfg: &CongPhapConfig, tier: usize) -> i64 {
    cfg.tier_max_realm
        .get(tier.min(cfg.tier_max_realm.len().saturating_sub(1)))
        .copied()
        .unwrap_or(0)
}

fn tech_one_speed(
    person: &PersonRecord,
    lc: &LinhCan,
    entry: &TechniqueEntryView,
    cfg: &CongPhapConfig,
) -> f64 {
    let r = person.realm_index + 1;
    let max_r = tier_max_realm(cfg, entry.tier) + 1;
    let cap = (3 * r).min(entry.layers);
    let d = (cap - entry.layer).max(0);
    let l = (1.0 - cfg.layer_speed_penalty * (d as f64)).max(cfg.layer_speed_floor);
    let par_tier = cfg
        .tier_max_realm
        .iter()
        .position(|&mr| mr >= person.realm_index)
        .unwrap_or(cfg.tier_max_realm.len().saturating_sub(1));
    let par_speed = cfg
        .tier_speed_mult
        .get(par_tier)
        .copied()
        .unwrap_or(1.0)
        .max(1e-6);
    let own_speed = cfg
        .tier_speed_mult
        .get(entry.tier.min(cfg.tier_speed_mult.len().saturating_sub(1)))
        .copied()
        .unwrap_or(1.0);
    let (edge, beyond) = if r <= max_r {
        (own_speed / par_speed, 1.0)
    } else {
        (1.0, cfg.beyond_realm_mult)
    };
    let n = lc.base_count().clamp(1, 5);
    let g = if n == 5 && person.realm_index == 0 {
        cfg.count_gain_qr_5
    } else {
        cfg.count_gain[n - 1]
    };
    let match_v = avg_purity(lc, entry) / 100.0;
    cfg.tech_norm / g.max(1e-6) * edge * match_v * l * beyond * efficiency_mult(lc, entry)
}

/// Builds the typed [`CharacterFateDto`] covering owned perks, protagonist edge, Cơ Duyên
/// quota, and Heavenly Tribulation preview (`T-031`).
#[must_use]
pub(super) fn build_character_fate(
    person: &PersonRecord,
    session: &SessionState,
    gd: &GameData,
    locale: &str,
    origin_label: Option<String>,
    background_label: Option<String>,
    compiled_has_escape_art: Option<bool>,
) -> CharacterFateDto {
    let perks = build_fate_perks(person, gd, locale);
    let edge = build_fate_edge(person, session, gd);
    let tribulation = person
        .is_player
        .then(|| build_fate_tribulation(person, session, gd, locale, compiled_has_escape_art));
    CharacterFateDto {
        birth_mode: person
            .birth_mode
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned),
        origin_id: person
            .origin
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned),
        origin_name: origin_label,
        background: background_label,
        perks,
        edge,
        tribulation,
    }
}

fn build_fate_perks(
    person: &PersonRecord,
    gd: &GameData,
    locale: &str,
) -> Vec<CharacterFatePerkDto> {
    let perk_defs = gd
        .character_edges
        .sections
        .get("perks")
        .and_then(DataVal::as_list);
    let mut out = Vec::new();
    for raw in &person.perks {
        let Some(pid) = raw
            .as_str()
            .or_else(|| raw.get("id").and_then(Value::as_str))
            .map(str::trim)
            .filter(|s| !s.is_empty())
        else {
            continue;
        };
        if out.iter().any(|p: &CharacterFatePerkDto| p.id == pid) {
            continue;
        }
        let def = perk_defs.and_then(|list| {
            list.iter()
                .find(|entry| entry.get("id").and_then(DataVal::as_str) == Some(pid))
        });
        let name = gd
            .l10n_str(locale, "character_edges", pid, "name")
            .or_else(|| def.and_then(|d| d.get("name").and_then(DataVal::as_str)))
            .filter(|s| !s.trim().is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| humanize_stat_or_art_label(pid));
        let description = gd
            .l10n_str(locale, "character_edges", pid, "desc")
            .or_else(|| def.and_then(|d| d.get("desc").and_then(DataVal::as_str)))
            .unwrap_or("")
            .trim()
            .to_owned();
        let mut effects = Vec::new();
        if let Some(effs) = def.and_then(|d| d.get("effects").and_then(DataVal::as_list)) {
            for e in effs {
                if let Some(stat) = e.get("stat").and_then(DataVal::as_str)
                    && let Some(val) = e.get("value").and_then(DataVal::as_f64)
                    && val.is_finite()
                {
                    let lbl = humanize_stat_or_art_label(stat);
                    if matches!(
                        stat,
                        "safe_failure" | "dan_doc_no_penalty" | "single_artifact"
                    ) {
                        effects.push(lbl);
                    } else {
                        let unit = if stat.ends_with("_pct")
                            || stat.ends_with("_chance")
                            || stat.ends_with("_success")
                        {
                            "%"
                        } else {
                            ""
                        };
                        effects.push(format!("{lbl} {val:+.0}{unit}"));
                    }
                }
            }
        }
        out.push(CharacterFatePerkDto {
            id: pid.to_owned(),
            name,
            description,
            effects: (!effects.is_empty()).then_some(effects),
        });
    }
    out
}

fn build_fate_edge(
    person: &PersonRecord,
    session: &SessionState,
    gd: &GameData,
) -> CharacterFateEdgeDto {
    let max_realm = gd.realms.len().saturating_sub(1).max(4) as i64;
    let edge_on = person.is_player && session.edge;
    let has_next_gate = edge_on && person.realm_index >= 0 && person.realm_index < max_realm;
    if !has_next_gate {
        return CharacterFateEdgeDto {
            edge_on,
            gate_bonus_pp: 0.0,
            co_duyen_left: 0,
            co_duyen_limit: 0,
            co_duyen_used: 0,
        };
    }
    let idx = person.realm_index.max(0) as usize;
    let player_cfg = gd.character_edges.sections.get("player");
    const DEF_BONUS: [f64; 4] = [18.0, 9.0, 18.0, 16.0];
    const DEF_CD: [u32; 4] = [3, 3, 2, 2];
    let gate_bonus_pp = player_cfg
        .and_then(|p| p.get("breakthrough_bonus_by_gate"))
        .and_then(DataVal::as_list)
        .and_then(|l| l.get(idx))
        .and_then(DataVal::as_f64)
        .filter(|v| v.is_finite())
        .unwrap_or_else(|| DEF_BONUS[idx.min(DEF_BONUS.len() - 1)]);
    let co_duyen_limit = player_cfg
        .and_then(|p| p.get("co_duyen_per_realm"))
        .and_then(DataVal::as_list)
        .and_then(|l| l.get(idx))
        .and_then(DataVal::as_i64)
        .map_or_else(|| DEF_CD[idx.min(DEF_CD.len() - 1)], |v| v.max(0) as u32);
    let idx_key = person.realm_index.to_string();
    let realm_slug = gd.realms.iter().nth(idx).map(|(_, slug, _)| slug);
    let co_duyen_used = session
        .co_duyen_used
        .get(&idx_key)
        .or_else(|| realm_slug.and_then(|sl| session.co_duyen_used.get(sl)))
        .and_then(|v| v.as_u64().or_else(|| v.as_f64().map(|f| f.max(0.0) as u64)))
        .unwrap_or(0) as u32;
    let co_duyen_left = co_duyen_limit.saturating_sub(co_duyen_used);
    CharacterFateEdgeDto {
        edge_on,
        gate_bonus_pp,
        co_duyen_left,
        co_duyen_limit,
        co_duyen_used,
    }
}

fn build_fate_tribulation(
    person: &PersonRecord,
    session: &SessionState,
    gd: &GameData,
    locale: &str,
    compiled_has_escape_art: Option<bool>,
) -> CharacterTribulationPreviewDto {
    let enabled = session.tribulation_enabled && is_tribulation_enabled(gd);
    let max_realm = gd.realms.len().saturating_sub(1).max(4) as i64;
    let step_opt = step_for_realm(gd, person.realm_index).or_else(|| {
        (person.realm_index >= max_realm)
            .then(|| step_by_id(gd, "hoa_than_to_ascension"))
            .flatten()
    });
    let pending_reward =
        !sim_story::events::pulse::is_empty_pending_event(&session.pending_tribulation_reward);
    let has_escape_art =
        compiled_has_escape_art.unwrap_or_else(|| person_has_escape_art(person, gd));
    let Some(step) = step_opt else {
        return CharacterTribulationPreviewDto {
            enabled,
            has_upcoming_step: false,
            step_id: None,
            step_name: None,
            wave_count: 0,
            boss_pool_count: 0,
            boss_names: None,
            has_escape_art,
            pending_reward,
        };
    };
    let lang = Lang::of(locale);
    let step_name = gd
        .l10n_str(locale, "tribulation_rules", &step.id, "name")
        .map(str::to_owned)
        .filter(|s| !s.trim().is_empty())
        .or_else(|| (!step.name.trim().is_empty()).then(|| step.name.clone()))
        .unwrap_or_else(|| match lang {
            Lang::Vi => humanize_stat_or_art_label(&step.id),
            Lang::Zh => "天劫".to_owned(),
            Lang::En => humanize_stat_or_art_label(&step.id),
        });
    let bosses = bosses_for_step(gd, &step.id);
    let boss_names: Vec<String> = bosses
        .iter()
        .map(|b| {
            gd.l10n_str(locale, "tribulation_bosses", &b.id, "name")
                .map(str::to_owned)
                .filter(|s| !s.trim().is_empty())
                .unwrap_or_else(|| b.name.clone())
        })
        .collect();
    CharacterTribulationPreviewDto {
        enabled,
        has_upcoming_step: true,
        step_id: Some(step.id),
        step_name: Some(step_name),
        wave_count: len_u32(step.wave_count),
        boss_pool_count: len_u32(bosses.len()),
        boss_names: (!boss_names.is_empty()).then_some(boss_names),
        has_escape_art,
        pending_reward,
    }
}

fn person_has_escape_art(person: &PersonRecord, gd: &GameData) -> bool {
    let check_art = |art_id: &str| {
        gd.combat_arts.get_by_key(art_id).is_some_and(|art| {
            art.kind.eq_ignore_ascii_case("escape")
                || art
                    .tags
                    .iter()
                    .any(|t| matches!(t.as_str(), "escape" | "flee" | "retreat"))
        })
    };
    if let Some(diag) = person.diagram.as_ref() {
        if !diag.slots.is_empty() {
            return diag
                .slots
                .iter()
                .any(|slot| slot.art_id.as_deref().is_some_and(check_art));
        }
        return diag.placement.iter().any(|a| check_art(a));
    }
    false
}
