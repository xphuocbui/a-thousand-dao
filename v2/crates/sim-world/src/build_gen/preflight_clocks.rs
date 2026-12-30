//! E10 stance-coexistence / clock-conflict analyzer and `CombatArtDef` resolver
//! mirroring `build_preflight_analyzer.gd`.

use sim_data::{CombatArtDef, DataVal, GameData};

use super::preflight::{
    PreflightArt, PreflightContext, PreflightInput, PreflightScopedMod, canon_tag,
    expand_aliased_tags,
};

const COEXISTING_STANCE_IDS: &[&str] = &[
    "the-pot-is-finished",
    "rooted-form",
    "haze-field",
    "pine-against-the-wind",
    "deep-winter-form",
    "eighth-month-snow",
];

/// State/stance declaration attached to a [`PreflightArt`] for E10 coexistence analysis.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct PreflightStateDef {
    pub id: String,
    pub stance_group: String,
    pub coexists_with_any: bool,
    pub coexists_with: Vec<String>,
}

/// Status declaration attached to a [`PreflightArt`] for Rule 9 single-art decay analysis.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct PreflightStatusDef {
    pub id: String,
    pub dur: f64,
}

/// Keystone stat override or tax surfaced by E7 preflight analysis.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct PreflightStatOverride {
    pub stat: String,
    pub before: f64,
    pub after: String,
    pub source_name: String,
    pub severity: String,
    pub kind: String,
}

/// Legal dual-stance coexistence badge (`E10`).
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct PreflightStancePair {
    pub art_a: String,
    pub art_b: String,
    pub name_a: String,
    pub name_b: String,
    pub group_a: String,
    pub group_b: String,
}

/// Stance group or cap clash diagnostic (`E10`).
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct PreflightStanceClash {
    pub art_a: String,
    pub art_b: String,
    pub name_a: String,
    pub name_b: String,
    pub group: String,
    /// `"same_group"`, `"non_coexisting"`, or `"stance_cap"`.
    pub reason: String,
}

/// Sequence-breaker, charge-poacher, or CD > decay clock conflict (`E10`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct PreflightClockConflict {
    pub kind: String,
    pub art_ids: Vec<String>,
    pub source_name: String,
    pub cd: f64,
    pub window: f64,
    pub detail_code: String,
}

/// Aggregated scoped-match entry per notable or item (`E9`).
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct PreflightGroupMatch {
    pub source_id: String,
    pub source_name: String,
    pub matched_art_ids: Vec<String>,
    pub matched_art_count: usize,
    pub inactive: bool,
}

/// Strips trailing `" (...)"` parenthetical suffix from a combat effect label.
#[must_use]
pub fn short_eff_name(raw: &str) -> String {
    let trimmed = raw.trim();
    match trimmed.find(" (") {
        Some(idx) => trimmed[..idx].trim().to_owned(),
        None => trimmed.to_owned(),
    }
}

/// Mirrors `StateDef::can_coexist_with` and `build_preflight_analyzer.gd:states_can_coexist`.
#[must_use]
pub fn states_can_coexist(s1: &PreflightStateDef, s2: &PreflightStateDef) -> bool {
    let g1 = s1.stance_group.trim();
    let g2 = s2.stance_group.trim();
    if !g1.is_empty() && !g2.is_empty() && g1 == g2 {
        return false;
    }
    if s1.coexists_with_any || s2.coexists_with_any {
        return true;
    }
    let id1 = s1.id.trim();
    let id2 = s2.id.trim();
    if (!id2.is_empty() && s1.coexists_with.iter().any(|x| x.trim() == id2))
        || (!id1.is_empty() && s2.coexists_with.iter().any(|x| x.trim() == id1))
    {
        return true;
    }
    !g1.is_empty() && !g2.is_empty() && g1 != g2
}

/// Minimum elapsed seconds from cast 1 to cast `n_casts` across `effective_cds`.
#[must_use]
pub fn min_time_to_n_casts(n_casts: usize, effective_cds: &[f64]) -> f64 {
    if n_casts <= 1 {
        return if effective_cds.is_empty() {
            f64::INFINITY
        } else {
            0.0
        };
    }
    let valid_cds: Vec<f64> = effective_cds
        .iter()
        .copied()
        .filter(|&c| c.is_finite() && c > 0.0)
        .collect();
    if valid_cds.is_empty() {
        return f64::INFINITY;
    }
    let mut stamps = Vec::with_capacity(valid_cds.len().saturating_mul(n_casts));
    for cd in valid_cds {
        for k in 0..n_casts {
            stamps.push((k as f64) * cd);
        }
    }
    stamps.sort_by(f64::total_cmp);
    stamps
        .get(n_casts - 1)
        .map_or(f64::INFINITY, |&t| (t * 10_000.0).round() / 10_000.0)
}

/// Canonical tag bag for an art (element + extra_elements + tags + kind + runtime aliases).
#[must_use]
pub(super) fn art_canon_tag_set(art: &PreflightArt) -> Vec<String> {
    let mut bag: Vec<String> = Vec::new();
    let mut push_unique = |raw: &str| {
        let c = canon_tag(raw);
        if !c.is_empty() && !bag.contains(&c) {
            bag.push(c);
        }
    };
    push_unique("art");
    if art.debuff {
        push_unique("debuff");
    }
    if art.buff {
        push_unique("buff");
    }
    push_unique(&art.element);
    for ex in &art.extra_elements {
        push_unique(ex);
    }
    for t in &art.tags {
        push_unique(t);
    }
    push_unique(&art.kind);
    expand_aliased_tags(&mut bag, art.cooldown);
    bag
}

fn eff_cd_for(
    art: &PreflightArt,
    atags: &[String],
    base_spd_pct: f64,
    scoped_mods: &[PreflightScopedMod],
) -> f64 {
    if !art.cooldown.is_finite() || art.cooldown <= 0.0 {
        return 0.0;
    }
    let mut extra = 0.0;
    for sm in scoped_mods {
        if sm.stat != "art_speed_pct" || sm.scope.is_empty() {
            continue;
        }
        if sm.scope.iter().all(|s| {
            let cs = canon_tag(s);
            !cs.is_empty() && atags.iter().any(|t| t == &cs)
        }) {
            extra += sm.value;
        }
    }
    art.cooldown / (1.0 + (base_spd_pct + extra) / 100.0).max(0.25)
}

fn snap_centi(v: f64) -> f64 {
    (v * 100.0).round() / 100.0
}

pub(super) fn detect_stances_and_clocks(
    active_arts: &[PreflightArt],
    input: &PreflightInput,
    ctx: &PreflightContext,
) -> (
    Vec<PreflightStancePair>,
    Vec<PreflightStanceClash>,
    Vec<PreflightClockConflict>,
) {
    let art_tags: Vec<Vec<String>> = active_arts.iter().map(art_canon_tag_set).collect();
    let mut stance_entries: Vec<(&PreflightArt, Option<&PreflightStateDef>)> = Vec::new();
    for art in active_arts {
        let is_stance = art
            .tags
            .iter()
            .any(|t| t.trim().eq_ignore_ascii_case("stance"));
        if !is_stance {
            continue;
        }
        let st = art.states.iter().find(|s| !s.id.trim().is_empty());
        if st.is_none() && !COEXISTING_STANCE_IDS.contains(&art.id.as_str()) {
            continue;
        }
        stance_entries.push((art, st));
    }

    let mut coexisting_pairs = Vec::new();
    let mut stance_clashes = Vec::new();
    for i in 0..stance_entries.len() {
        let (ai, si) = stance_entries[i];
        let gi = si.map_or("", |s| s.stance_group.trim());
        for &(aj, sj) in &stance_entries[(i + 1)..] {
            let gj = sj.map_or("", |s| s.stance_group.trim());
            let can_co = match (si, sj) {
                (Some(s1), Some(s2)) => states_can_coexist(s1, s2),
                _ => {
                    COEXISTING_STANCE_IDS.contains(&ai.id.as_str())
                        || COEXISTING_STANCE_IDS.contains(&aj.id.as_str())
                }
            };
            let na = if ai.name.is_empty() { &ai.id } else { &ai.name };
            let nb = if aj.name.is_empty() { &aj.id } else { &aj.name };
            if can_co {
                coexisting_pairs.push(PreflightStancePair {
                    art_a: ai.id.clone(),
                    art_b: aj.id.clone(),
                    name_a: na.clone(),
                    name_b: nb.clone(),
                    group_a: gi.to_owned(),
                    group_b: gj.to_owned(),
                });
            } else {
                let reason = if !gi.is_empty() && gi == gj {
                    "same_group"
                } else {
                    "non_coexisting"
                };
                stance_clashes.push(PreflightStanceClash {
                    art_a: ai.id.clone(),
                    art_b: aj.id.clone(),
                    name_a: na.clone(),
                    name_b: nb.clone(),
                    group: if gi == gj {
                        gi.to_owned()
                    } else {
                        String::new()
                    },
                    reason: reason.to_owned(),
                });
            }
        }
    }
    if stance_entries.len() > 2 && stance_clashes.is_empty() {
        let a0 = stance_entries[0].0;
        let a2 = stance_entries[2].0;
        stance_clashes.push(PreflightStanceClash {
            art_a: a0.id.clone(),
            art_b: a2.id.clone(),
            name_a: if a0.name.is_empty() {
                a0.id.clone()
            } else {
                a0.name.clone()
            },
            name_b: if a2.name.is_empty() {
                a2.id.clone()
            } else {
                a2.name.clone()
            },
            group: String::new(),
            reason: "stance_cap".to_owned(),
        });
    }

    let conflicts = detect_clock_conflicts(active_arts, &art_tags, input, ctx);
    (coexisting_pairs, stance_clashes, conflicts)
}

fn detect_clock_conflicts(
    active_arts: &[PreflightArt],
    art_tags: &[Vec<String>],
    input: &PreflightInput,
    ctx: &PreflightContext,
) -> Vec<PreflightClockConflict> {
    let mut conflicts = Vec::new();
    let find_art = |id: &str| active_arts.iter().position(|a| a.id == id);
    let art_name = |a: &PreflightArt| {
        if a.name.is_empty() {
            a.id.clone()
        } else {
            a.name.clone()
        }
    };
    let spd_pct = ctx
        .unscoped_stats
        .get("art_speed_pct")
        .copied()
        .unwrap_or(0.0);
    let held_short: Vec<String> = ctx.held_effects.iter().map(|s| short_eff_name(s)).collect();
    let has_held = |name: &str| held_short.iter().any(|h| h == name);

    // Rule 1: rooted-form suppresses thorn-rain.
    if let (Some(ri), Some(_)) = (find_art("rooted-form"), find_art("thorn-rain")) {
        conflicts.push(PreflightClockConflict {
            kind: "stance_suppression".to_owned(),
            art_ids: vec!["rooted-form".to_owned(), "thorn-rain".to_owned()],
            source_name: art_name(&active_arts[ri]),
            cd: 0.0,
            window: 0.0,
            detail_code: "rooted_thorn_rain".to_owned(),
        });
    }

    // Rule 2: the-handle-points-east + non-metal non-rolled authored art.
    if let Some(hi) = find_art("the-handle-points-east") {
        let mut ids = vec!["the-handle-points-east".to_owned()];
        for (i, a) in active_arts.iter().enumerate() {
            if i != hi && !a.is_common_rolled && !art_tags[i].iter().any(|t| t == "metal") {
                ids.push(a.id.clone());
            }
        }
        if ids.len() > 1 {
            conflicts.push(PreflightClockConflict {
                kind: "sequence_breaker".to_owned(),
                art_ids: ids,
                source_name: art_name(&active_arts[hi]),
                cd: 0.0,
                window: 0.0,
                detail_code: "handle_points_east_non_metal".to_owned(),
            });
        }
    }

    // Rule 3: remnant-next-movement + other non-rolled song art unless protect_counter is held.
    let protect_counter = ctx.has_protect_counter || has_held("Unbroken Measure");
    if let Some(ri) = find_art("remnant-next-movement")
        && !protect_counter
    {
        let mut ids = vec!["remnant-next-movement".to_owned()];
        for (i, a) in active_arts.iter().enumerate() {
            if i != ri && !a.is_common_rolled && art_tags[i].iter().any(|t| t == "song") {
                ids.push(a.id.clone());
            }
        }
        if ids.len() > 1 {
            conflicts.push(PreflightClockConflict {
                kind: "sequence_breaker".to_owned(),
                art_ids: ids,
                source_name: art_name(&active_arts[ri]),
                cd: 0.0,
                window: 0.0,
                detail_code: "remnant_song_reset".to_owned(),
            });
        }
    }

    // Rule 4: counterweight-palm + fast (<= 2.5s) damaging non-earth/non-metal non-rolled art.
    if let Some(ci) = find_art("counterweight-palm") {
        let mut ids = vec!["counterweight-palm".to_owned()];
        for (i, a) in active_arts.iter().enumerate() {
            if i == ci || a.is_common_rolled {
                continue;
            }
            if a.cooldown > 0.0
                && a.cooldown <= 2.5
                && a.c_art > 0.0
                && !art_tags[i].iter().any(|t| t == "earth" || t == "metal")
            {
                ids.push(a.id.clone());
            }
        }
        if ids.len() > 1 {
            conflicts.push(PreflightClockConflict {
                kind: "sequence_breaker".to_owned(),
                art_ids: ids,
                source_name: art_name(&active_arts[ci]),
                cd: 0.0,
                window: 0.0,
                detail_code: "counterweight_fast_break".to_owned(),
            });
        }
    }

    // Rule 5: non-rolled coin-shot poaching empower charges without any coin-tagged art.
    let has_coin_tag = art_tags.iter().any(|ts| ts.iter().any(|t| t == "coin"));
    if let Some(ci) = find_art("coin-shot")
        && !active_arts[ci].is_common_rolled
        && !has_coin_tag
        && (find_art("assay-the-ore").is_some() || active_arts.iter().any(|a| a.has_empower))
    {
        conflicts.push(PreflightClockConflict {
            kind: "charge_poacher".to_owned(),
            art_ids: vec!["coin-shot".to_owned()],
            source_name: art_name(&active_arts[ci]),
            cd: 1.0,
            window: 0.0,
            detail_code: "coin_shot_poacher".to_owned(),
        });
    }

    // Rule 6: Read Aloud 3-cast 6.0s window across soul arts.
    if has_held("Read Aloud") {
        let mut soul_ids = Vec::new();
        let mut scds = Vec::new();
        for (i, a) in active_arts.iter().enumerate() {
            let is_soul =
                a.soul_pct > 0.0 || a.soul_part > 0.0 || art_tags[i].iter().any(|t| t == "soul");
            if is_soul {
                soul_ids.push(a.id.clone());
                let c = eff_cd_for(a, &art_tags[i], spd_pct, &input.scoped_mods);
                if c > 0.0 {
                    scds.push(c);
                }
            }
        }
        let min_t = min_time_to_n_casts(3, &scds);
        if min_t > 6.0 + 1e-6 {
            conflicts.push(PreflightClockConflict {
                kind: "clock_window".to_owned(),
                art_ids: soul_ids,
                source_name: "Read Aloud".to_owned(),
                cd: min_t,
                window: 6.0,
                detail_code: "read_aloud_window".to_owned(),
            });
        }
    }

    // Rule 7: a-branch-in-spring solo decay (> 5.5s without another poison or wood+debuff art).
    if let Some(bi) = find_art("a-branch-in-spring") {
        let has_partner = active_arts.iter().enumerate().any(|(i, a)| {
            i != bi
                && (art_tags[i].iter().any(|t| t == "poison")
                    || (a.debuff && art_tags[i].iter().any(|t| t == "wood")))
        });
        let bcd = eff_cd_for(&active_arts[bi], &art_tags[bi], spd_pct, &input.scoped_mods);
        if !has_partner && bcd > 5.5 + 1e-6 {
            conflicts.push(PreflightClockConflict {
                kind: "clock_window".to_owned(),
                art_ids: vec!["a-branch-in-spring".to_owned()],
                source_name: art_name(&active_arts[bi]),
                cd: snap_centi(bcd),
                window: 5.5,
                detail_code: "branch_in_spring_decay".to_owned(),
            });
        }
    }

    // Rule 8: the-pot-is-finished requires both fire and water partner arts.
    if let Some(pi) = find_art("the-pot-is-finished") {
        let pot_cd = eff_cd_for(&active_arts[pi], &art_tags[pi], spd_pct, &input.scoped_mods);
        let (mut has_f, mut has_w, mut fw_count) = (false, false, 0_usize);
        for (i, a) in active_arts.iter().enumerate() {
            if i == pi {
                continue;
            }
            match canon_tag(&a.element).as_str() {
                "fire" => {
                    has_f = true;
                    fw_count += 1;
                }
                "water" => {
                    has_w = true;
                    fw_count += 1;
                }
                _ => {}
            }
        }
        if !(has_f && has_w) || (pot_cd > 8.5 + 1e-6 && fw_count < 2) {
            conflicts.push(PreflightClockConflict {
                kind: "clock_window".to_owned(),
                art_ids: vec!["the-pot-is-finished".to_owned()],
                source_name: art_name(&active_arts[pi]),
                cd: snap_centi(pot_cd),
                window: 8.5,
                detail_code: "pot_finished_window".to_owned(),
            });
        }
    }

    // Rule 9: Single-art status decay (eff_cd > status dur + 0.5s).
    if active_arts.len() == 1 {
        let sole = &active_arts[0];
        let sole_cd = eff_cd_for(sole, &art_tags[0], spd_pct, &input.scoped_mods);
        for st in &sole.statuses {
            if st.dur > 0.0 && sole_cd > st.dur + 0.5 {
                conflicts.push(PreflightClockConflict {
                    kind: "cd_exceeds_decay".to_owned(),
                    art_ids: vec![sole.id.clone()],
                    source_name: art_name(sole),
                    cd: snap_centi(sole_cd),
                    window: snap_centi(st.dur),
                    detail_code: "sole_art_cd_exceeds_decay".to_owned(),
                });
                break;
            }
        }
    }

    conflicts
}

/// Resolves a [`PreflightArt`] from `gd.combat_arts` with full E7/E8/E9/E10 metadata.
#[must_use]
pub fn resolve_art_from_lib(
    aid: &str,
    gd: &GameData,
    adapted_copy: bool,
    is_common_rolled: bool,
) -> PreflightArt {
    let Some(def) = gd.combat_arts.get_by_key(aid) else {
        return PreflightArt {
            id: aid.to_owned(),
            name: aid.to_owned(),
            adapted_copy,
            is_common_rolled,
            ..PreflightArt::default()
        };
    };
    art_from_combat_def(def, adapted_copy, is_common_rolled)
}

fn art_from_combat_def(
    def: &CombatArtDef,
    adapted_copy: bool,
    is_common_rolled: bool,
) -> PreflightArt {
    let c_art = dv_f64(def.fields.get("c_art"));
    let soul_pct = dv_f64(def.fields.get("soul_pct"));
    let soul_part = dv_f64(def.fields.get("soul_part"));
    let c_heal = dv_f64(def.fields.get("c_heal"));
    let debuff = def.fields.get("debuff").is_some_and(dv_truthy);
    let buff = def.fields.get("buff").is_some_and(dv_truthy);
    let has_empower = matches!(def.fields.get("empower"), Some(DataVal::List(v)) if !v.is_empty());
    let mut is_offensive = c_art > 0.0 || soul_pct > 0.0 || soul_part > 0.0;
    for k in ["steps", "empower"] {
        if let Some(DataVal::List(arr)) = def.fields.get(k) {
            for sp in arr {
                if let DataVal::Map(m) = sp
                    && (dv_f64(m.get("c_art")) > 0.0 || dv_f64(m.get("soul_pct")) > 0.0)
                {
                    is_offensive = true;
                }
            }
        }
    }
    let mut root_has = Vec::new();
    let mut root_lacks = Vec::new();
    if let Some(DataVal::Map(req)) = def.fields.get("requires") {
        collect_str_or_list(req.get("root_has"), &mut root_has);
        collect_str_or_list(req.get("root_lacks"), &mut root_lacks);
    }
    let mut states = Vec::new();
    if let Some(DataVal::List(arr)) = def.fields.get("states") {
        for sv in arr {
            if let DataVal::Map(m) = sv {
                let id = dv_str(m.get("id"));
                if id.is_empty() {
                    continue;
                }
                let mut cw = Vec::new();
                let mut cw_any = false;
                match m.get("coexists_with") {
                    Some(DataVal::Bool(true)) => cw_any = true,
                    Some(DataVal::Str(s)) if s.trim() == "*" => cw_any = true,
                    other => collect_str_or_list(other, &mut cw),
                }
                states.push(PreflightStateDef {
                    id,
                    stance_group: dv_str(m.get("stance_group")),
                    coexists_with_any: cw_any,
                    coexists_with: cw,
                });
            }
        }
    }
    let mut statuses = Vec::new();
    if let Some(DataVal::List(arr)) = def.fields.get("statuses") {
        for sv in arr {
            if let DataVal::Map(m) = sv {
                statuses.push(PreflightStatusDef {
                    id: dv_str(m.get("id")),
                    dur: dv_f64(m.get("dur")),
                });
            }
        }
    }
    let (mut has_summon_action, mut has_heal_action, mut has_damage_action) = (false, false, false);
    if let Some(DataVal::List(efs)) = def.fields.get("effects") {
        for ef in efs {
            if let DataVal::Map(m) = ef
                && let Some(DataVal::List(acts)) = m.get("do")
            {
                for act in acts {
                    if let DataVal::Map(am) = act {
                        if am.contains_key("summon") {
                            has_summon_action = true;
                            if let Some(DataVal::Map(sm)) = am.get("summon")
                                && dv_f64(sm.get("c")) > 0.0
                            {
                                has_damage_action = true;
                            }
                        }
                        if am.contains_key("heal") {
                            has_heal_action = true;
                        }
                        if am.contains_key("free_hit") || am.contains_key("return_damage") {
                            has_damage_action = true;
                        }
                    }
                }
            }
        }
    }
    let mut extra_elements = Vec::new();
    collect_str_or_list(def.fields.get("extra_elements"), &mut extra_elements);
    PreflightArt {
        id: def.id.clone(),
        name: if def.name.is_empty() {
            def.id.clone()
        } else {
            def.name.clone()
        },
        element: def.element.clone(),
        tags: def.tags.clone(),
        extra_elements,
        is_offensive,
        adapted_copy,
        root_has,
        root_lacks,
        cooldown: f64::from(def.cooldown),
        kind: def.kind.clone(),
        c_art,
        soul_pct,
        soul_part,
        c_heal,
        debuff,
        buff,
        has_empower,
        is_common_rolled,
        states,
        statuses,
        has_summon_action,
        has_heal_action,
        has_damage_action,
    }
}

pub(super) fn dv_f64(v: Option<&DataVal>) -> f64 {
    match v {
        Some(DataVal::Float(f)) => *f,
        Some(DataVal::Int(i)) => *i as f64,
        _ => 0.0,
    }
}

pub(super) fn dv_str(v: Option<&DataVal>) -> String {
    match v {
        Some(DataVal::Str(s)) => s.trim().to_owned(),
        _ => String::new(),
    }
}

fn dv_truthy(v: &DataVal) -> bool {
    match v {
        DataVal::Null => false,
        DataVal::Bool(b) => *b,
        DataVal::Int(i) => *i != 0,
        DataVal::Float(f) => f.abs() > 1e-9,
        DataVal::Str(s) => !s.is_empty(),
        DataVal::List(a) => !a.is_empty(),
        DataVal::Map(m) => !m.is_empty(),
    }
}

fn collect_str_or_list(v: Option<&DataVal>, out: &mut Vec<String>) {
    match v {
        Some(DataVal::Str(s)) if !s.trim().is_empty() => out.push(s.trim().to_owned()),
        Some(DataVal::List(arr)) => {
            for x in arr {
                if let DataVal::Str(s) = x
                    && !s.trim().is_empty()
                {
                    out.push(s.trim().to_owned());
                }
            }
        }
        _ => {}
    }
}

pub(super) fn equipped_item_ids(eq: Option<&serde_json::Value>) -> Vec<&str> {
    fn push_id<'a>(out: &mut Vec<&'a str>, v: &'a serde_json::Value) {
        if let Some(s) = v.as_str().filter(|s| !s.is_empty())
            && !out.contains(&s)
        {
            out.push(s);
        }
    }
    let mut out = Vec::new();
    match eq {
        Some(serde_json::Value::Array(arr)) => {
            for v in arr {
                push_id(&mut out, v);
            }
        }
        Some(serde_json::Value::Object(map)) => {
            for v in map.values() {
                match v {
                    serde_json::Value::Array(arr) => {
                        for x in arr {
                            push_id(&mut out, x);
                        }
                    }
                    other => push_id(&mut out, other),
                }
            }
        }
        _ => {}
    }
    out
}

pub(super) fn named_item_sources<'a>(
    gd: &'a GameData,
    named_id: &str,
) -> Option<(&'a [DataVal], &'a [sim_data::CombatModDef], &'a [DataVal])> {
    if let Some(it_lib) = gd.combat_items.get_by_key(named_id) {
        return Some((&it_lib.arts, &it_lib.modifiers, &it_lib.effects));
    }
    gd.named_items.get_by_key(named_id).map(|it_def| {
        (
            it_def.arts.as_slice(),
            it_def.modifiers.as_slice(),
            it_def.effects.as_slice(),
        )
    })
}
