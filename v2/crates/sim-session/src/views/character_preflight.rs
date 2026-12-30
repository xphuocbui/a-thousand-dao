//! Maps pure `sim_world::build_gen::preflight::analyze_person` diagnostics onto `BuildPreflightDto`
//! and re-exports pre-fight telegraph hints (`E12`/`E14`/`E16`) from `character_preflight_telegraphs`.

#[path = "character_preflight_telegraphs.rs"]
mod telegraphs;

pub(crate) use telegraphs::resolve_fighter_telegraphs;

use sim_api::view_character::BreakthroughExtrasDto;
use sim_api::{
    BuildPreflightDto, PreflightRootLockDto, PreflightScopedMatchDto, PreflightStanceClashDto,
    PreflightStrippedArtDto,
};
use sim_data::{GameData, PersonRecord};
use sim_rules::character::{SheetContext, StatSheet, build_with_context};
use sim_rules::cultivation::rules::breakthrough_extras_breakdown;
use sim_state::WorldDb;
use sim_world::build_gen::preflight::{
    PreflightClockConflict, PreflightReport, analyze_person, canon_tag,
};

use crate::views::{humanize_stat_or_art_label, len_u32};

/// Builds a typed [`BuildPreflightDto`] for `person` using the pure `sim-world` preflight analyzer
/// and `sim-rules` C¹ breakthrough soft-knee breakdown.
#[must_use]
pub(crate) fn build_character_preflight(
    person: &PersonRecord,
    gd: &GameData,
    db: Option<&WorldDb>,
    sheet: Option<&StatSheet>,
) -> Option<BuildPreflightDto> {
    let report = analyze_person(person, gd, db, sheet);
    let owned_sheet;
    let sh = match sheet {
        Some(s) => s,
        None => {
            owned_sheet = build_with_context(gd, person, &SheetContext::default(), &[]);
            &owned_sheet
        }
    };
    let healing_pct = report.healing_pct;
    let bt_ex = breakthrough_extras_breakdown(person, gd, sh, 0, 0.0);
    let breakthrough_extras = BreakthroughExtrasDto {
        is_pill: bt_ex.is_pill,
        raw_extras_pp: bt_ex.raw_extras_pp,
        effective_extras_pp: bt_ex.effective_extras_pp,
        soft_knee_pp: bt_ex.soft_knee_pp,
        ceiling_pp: bt_ex.ceiling_pp,
        overflow_pp: bt_ex.overflow_pp,
        backlash_mitigation_frac: bt_ex.backlash_mitigation_frac,
    };
    Some(map_report_to_dto(
        &report,
        gd,
        healing_pct,
        breakthrough_extras,
    ))
}

fn resolve_art_display_name(gd: &GameData, art_id: &str, fallback_name: &str) -> String {
    if !fallback_name.trim().is_empty() && fallback_name != art_id {
        return fallback_name.to_owned();
    }
    gd.combat_arts
        .get_by_key(art_id)
        .map(|a| a.name.as_str())
        .filter(|s| !s.trim().is_empty())
        .map(str::to_owned)
        .unwrap_or_else(|| humanize_stat_or_art_label(art_id))
}

fn format_scope_label(raw: &str) -> String {
    let canon = canon_tag(raw);
    let src = if canon.is_empty() {
        raw.trim()
    } else {
        canon.as_str()
    };
    let titled: Vec<String> = src
        .split(['_', '-', ' '])
        .filter(|part| !part.is_empty())
        .map(|part| {
            let mut chars = part.chars();
            match chars.next() {
                Some(first) => {
                    let mut out = String::new();
                    out.extend(first.to_uppercase());
                    out.push_str(chars.as_str());
                    out
                }
                None => String::new(),
            }
        })
        .collect();
    if titled.is_empty() {
        humanize_stat_or_art_label(raw)
    } else {
        titled.join(" ")
    }
}

fn format_phantom_source_label(report: &PreflightReport, src_id: &str) -> String {
    if let Some(name) = report
        .source_names
        .get(src_id)
        .map(String::as_str)
        .filter(|s| !s.trim().is_empty())
    {
        return name.to_owned();
    }
    if let Some(stat_key) = src_id.strip_prefix("stat:") {
        return humanize_stat_or_art_label(stat_key);
    }
    humanize_stat_or_art_label(src_id)
}

fn format_clock_conflict_summary(gd: &GameData, ck: &PreflightClockConflict) -> String {
    match ck.detail_code.as_str() {
        "pot_finished_window" => {
            if ck.cd.is_finite() && ck.cd > ck.window + 1e-6 {
                return format!("{} ({:.1}s > {:.1}s)", ck.source_name, ck.cd, ck.window);
            }
            return format!("{} (needs Fire and Water partner arts)", ck.source_name);
        }
        "read_aloud_window" => {
            if ck.cd.is_finite() && ck.cd > ck.window + 1e-6 {
                return format!("{} ({:.1}s > {:.1}s)", ck.source_name, ck.cd, ck.window);
            }
            return format!(
                "{} (needs soul arts within {:.1}s window)",
                ck.source_name, ck.window
            );
        }
        _ => {}
    }
    if ck.window > 0.0 && ck.cd.is_finite() && ck.cd > ck.window + 1e-6 {
        return format!("{} ({:.1}s > {:.1}s)", ck.source_name, ck.cd, ck.window);
    }
    let partner_names: Vec<String> = ck
        .art_ids
        .iter()
        .skip(1)
        .take(3)
        .map(|aid| resolve_art_display_name(gd, aid, ""))
        .collect();
    let partners = if partner_names.is_empty() {
        String::new()
    } else if ck.art_ids.len() > 4 {
        format!(
            "{} (+{} more)",
            partner_names.join(", "),
            ck.art_ids.len() - 4
        )
    } else {
        partner_names.join(", ")
    };
    match ck.detail_code.as_str() {
        "rooted_thorn_rain" => {
            if partners.is_empty() {
                format!("{} suppresses Thorn Rain", ck.source_name)
            } else {
                format!("{} suppresses {partners}", ck.source_name)
            }
        }
        "handle_points_east_non_metal" => {
            if partners.is_empty() {
                format!("{} reset by non-metal art", ck.source_name)
            } else {
                format!("{} reset by {partners}", ck.source_name)
            }
        }
        "remnant_song_reset" => {
            if partners.is_empty() {
                format!("{} counter reset by competing song", ck.source_name)
            } else {
                format!("{} reset by {partners}", ck.source_name)
            }
        }
        "counterweight_fast_break" => {
            if partners.is_empty() {
                format!("{} cadence broken by fast art", ck.source_name)
            } else {
                format!("{} broken by {partners}", ck.source_name)
            }
        }
        "coin_shot_poacher" => format!("{} poaches empower charges", ck.source_name),
        _ => {
            if !partners.is_empty() {
                format!("{} ({partners})", ck.source_name)
            } else if !ck.kind.is_empty() {
                format!(
                    "{} ({})",
                    ck.source_name,
                    humanize_stat_or_art_label(&ck.kind)
                )
            } else {
                ck.source_name.clone()
            }
        }
    }
}

fn map_report_to_dto(
    report: &PreflightReport,
    gd: &GameData,
    healing_pct: f64,
    breakthrough_extras: BreakthroughExtrasDto,
) -> BuildPreflightDto {
    let stripped_arts = report
        .stripped_art_ids
        .iter()
        .map(|art_id| {
            let reason = report.stripped_art_reasons.get(art_id);
            PreflightStrippedArtDto {
                art_id: art_id.clone(),
                art_name: resolve_art_display_name(gd, art_id, ""),
                only_tag: reason.map_or_else(String::new, |r| r.only_tag.clone()),
                source_name: reason.map_or_else(String::new, |r| r.source_name.clone()),
            }
        })
        .collect();

    let root_locked_arts = report
        .root_locked_arts
        .iter()
        .map(|lock| PreflightRootLockDto {
            art_id: lock.art_id.clone(),
            art_name: resolve_art_display_name(gd, &lock.art_id, &lock.art_name),
            elem: lock.elem.clone(),
            elem_key: lock.elem_key.clone(),
            gate: lock.gate.clone(),
            required: lock.required,
            current: lock.current,
            adapted_copy: lock.adapted_copy,
        })
        .collect();

    let scoped_matches = report
        .scoped_matches
        .iter()
        .map(|m| {
            let source_name = report
                .source_names
                .get(&m.source_id)
                .map(String::as_str)
                .filter(|s| !s.trim().is_empty())
                .or_else(|| {
                    report
                        .notable_matches
                        .get(&m.source_id)
                        .or_else(|| report.item_matches.get(&m.source_id))
                        .map(|g| g.source_name.as_str())
                        .filter(|s| !s.trim().is_empty())
                })
                .map(str::to_owned)
                .unwrap_or_else(|| humanize_stat_or_art_label(&m.source_id));
            let scope: Vec<String> = m
                .scope
                .iter()
                .map(|s| {
                    let c = canon_tag(s);
                    if c.is_empty() { s.clone() } else { c }
                })
                .collect();
            let scope_labels: Vec<String> = m.scope.iter().map(|s| format_scope_label(s)).collect();
            PreflightScopedMatchDto {
                source_id: m.source_id.clone(),
                source_name,
                stat: m.stat.clone(),
                scope,
                matched_art_ids: m.matched_art_ids.clone(),
                matched_art_count: len_u32(m.matched_art_count),
                inactive: m.inactive,
                scope_labels: (!scope_labels.is_empty()).then_some(scope_labels),
            }
        })
        .collect();

    let stance_clashes = report
        .stance_clashes
        .iter()
        .map(|cl| PreflightStanceClashDto {
            art_a: cl.art_a.clone(),
            art_b: cl.art_b.clone(),
            name_a: resolve_art_display_name(gd, &cl.art_a, &cl.name_a),
            name_b: resolve_art_display_name(gd, &cl.art_b, &cl.name_b),
            group: cl.group.clone(),
            reason: cl.reason.clone(),
        })
        .collect();

    let coexisting_stance_labels = report
        .coexisting_stance_pairs
        .iter()
        .map(|pair| {
            let na = resolve_art_display_name(gd, &pair.art_a, &pair.name_a);
            let nb = resolve_art_display_name(gd, &pair.art_b, &pair.name_b);
            format!("{na} + {nb}")
        })
        .collect();

    let clock_conflict_summaries: Vec<String> = report
        .clock_conflicts
        .iter()
        .map(|ck| format_clock_conflict_summary(gd, ck))
        .collect();
    // Intentional T-012 wire contract mirror (`R1-NIT-02` guardrail).
    let clock_conflict_details =
        (!clock_conflict_summaries.is_empty()).then(|| clock_conflict_summaries.clone());

    let phantom_companion_labels: Vec<String> = report
        .phantom_companion_sources
        .iter()
        .map(|src| format_phantom_source_label(report, src))
        .collect();

    let stat_override_summaries = report
        .stat_overrides
        .values()
        .map(|ov| {
            let stat_label = humanize_stat_or_art_label(&ov.stat);
            format!(
                "{stat_label}: {:.0} -> {} ({})",
                ov.before, ov.after, ov.source_name
            )
        })
        .collect();

    BuildPreflightDto {
        total_art_count: len_u32(report.total_art_count),
        active_art_count: len_u32(report.active_art_count),
        active_art_ratio: report.active_art_ratio.clone(),
        active_art_ids: report.active_art_ids.clone(),
        stripped_arts,
        root_locked_arts,
        adapted_art_ids: report.adapted_art_ids.clone(),
        has_zero_offense: report.has_zero_offense,
        scoped_matches,
        phantom_companion_sources: report.phantom_companion_sources.clone(),
        dead_healing: report.dead_healing,
        stance_clashes,
        coexisting_stance_labels,
        clock_conflict_summaries,
        stat_override_summaries,
        error_count: len_u32(report.error_count),
        warning_count: len_u32(report.warning_count),
        positive_count: len_u32(report.positive_count),
        is_clean: report.is_clean,
        healing_pct: Some(healing_pct),
        breakthrough_extras: Some(breakthrough_extras),
        dead_healing_target: report.dead_healing_target.clone(),
        phantom_companion_labels: (!phantom_companion_labels.is_empty())
            .then_some(phantom_companion_labels),
        clock_conflict_details,
    }
}
