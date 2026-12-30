//! Pure build preflight analyzer mirroring `build_preflight_analyzer.gd`.
//!
//! Includes full `art_tag_grant` propagation, `only_tag` compile-time art stripping,
//! and BOTH `requires.root_has` and `requires.root_lacks` padlocks (Mutation Bug #7, `64b8fa496`).

use sim_core::OrdMap;

pub use super::preflight_clocks::{
    PreflightClockConflict, PreflightGroupMatch, PreflightStanceClash, PreflightStancePair,
    PreflightStatOverride, PreflightStateDef, PreflightStatusDef, min_time_to_n_casts,
    resolve_art_from_lib, short_eff_name, states_can_coexist,
};
use super::preflight_clocks::{art_canon_tag_set, detect_stances_and_clocks};
pub use super::preflight_extract::{analyze_person, analyze_with_gd};

/// Maximum context tags allowed on one art during `art_tag_grant` propagation.
pub const MAX_CTX_TAGS: usize = 16;

const CANON_ELEMENTS: &[&str] = &[
    "metal", "wood", "water", "fire", "earth", "thunder", "light", "ice", "dark", "wind", "blood",
    "void", "chaos",
];

/// Canonicalizes an element or tag synonym to its lower-case English canonical key
/// matching `build_preflight_analyzer.gd:_TAG_CANON`.
#[must_use]
pub fn canon_tag(raw: &str) -> String {
    let low = raw.trim().to_ascii_lowercase();
    match low.as_str() {
        "phys" | "physical" => "physical".to_owned(),
        "metal" | "kim" => "metal".to_owned(),
        "wood" | "moc" => "wood".to_owned(),
        "water" | "thuy" => "water".to_owned(),
        "fire" | "hoa" => "fire".to_owned(),
        "earth" | "tho" => "earth".to_owned(),
        "thunder" | "lightning" | "loi" => "thunder".to_owned(),
        "light" | "quang" => "light".to_owned(),
        "ice" | "cold" | "frost" | "bang" => "ice".to_owned(),
        "dark" | "darkness" | "shadow" | "am" => "dark".to_owned(),
        "wind" | "phong" => "wind".to_owned(),
        "blood" | "huyet" => "blood".to_owned(),
        "void" | "hu_khong" => "void".to_owned(),
        "chaos" | "hon_don" => "chaos".to_owned(),
        "summon" | "creature" | "companion" => "companion".to_owned(),
        "ward" | "guard" => "guard".to_owned(),
        "sabre" | "saber" => "saber".to_owned(),
        other => other.to_owned(),
    }
}

/// Maps English or Vietnamese root synonyms to canonical Vietnamese `linh_can` keys
/// matching `build_preflight_analyzer.gd:_ROOT_KEY_BY_CANON`.
#[must_use]
pub fn root_key_by_canon(raw: &str) -> String {
    let c = canon_tag(raw);
    match c.as_str() {
        "metal" => "kim".to_owned(),
        "wood" => "moc".to_owned(),
        "water" => "thuy".to_owned(),
        "fire" => "hoa".to_owned(),
        "earth" => "tho".to_owned(),
        "thunder" => "loi".to_owned(),
        "light" => "quang".to_owned(),
        "ice" => "bang".to_owned(),
        "dark" => "am".to_owned(),
        "wind" => "phong".to_owned(),
        "blood" => "huyet".to_owned(),
        "void" => "hu_khong".to_owned(),
        "chaos" => "hon_don".to_owned(),
        other => other.to_owned(),
    }
}

/// Compile-time `art_tag_grant` rule attached to a held effect.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct ArtTagGrantRule {
    pub if_tag: String,
    pub add_tags: Vec<String>,
    pub also_element: Option<String>,
}

/// Candidate combat art input for [`analyze`].
#[derive(Debug, Default, Clone, PartialEq)]
pub struct PreflightArt {
    pub id: String,
    pub name: String,
    pub element: String,
    pub tags: Vec<String>,
    pub extra_elements: Vec<String>,
    pub is_offensive: bool,
    pub adapted_copy: bool,
    pub root_has: Vec<String>,
    pub root_lacks: Vec<String>,
    pub cooldown: f64,
    pub kind: String,
    pub c_art: f64,
    pub soul_pct: f64,
    pub soul_part: f64,
    pub c_heal: f64,
    pub buff: bool,
    pub debuff: bool,
    pub has_empower: bool,
    pub is_common_rolled: bool,
    pub states: Vec<PreflightStateDef>,
    pub statuses: Vec<PreflightStatusDef>,
    pub has_summon_action: bool,
    pub has_heal_action: bool,
    pub has_damage_action: bool,
}

/// Scoped modifier input for E9 `matched_art_count` analysis.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct PreflightScopedMod {
    pub source_id: String,
    pub source_name: String,
    pub source_kind: String,
    pub stat: String,
    pub scope: Vec<String>,
    pub value: f64,
}

/// Pure input bundle for [`analyze`] (stable 8-field struct; see [`PreflightContext`] for E10/extract fields).
#[derive(Debug, Default, Clone)]
pub struct PreflightInput {
    pub candidate_arts: Vec<PreflightArt>,
    pub art_tag_grants: Vec<ArtTagGrantRule>,
    /// `(required_tag, source_name)` pairs from `only_tag` keystones/effects.
    pub only_tags: Vec<(String, String)>,
    /// Owned root element/variant purities (`elem_key -> purity`).
    pub root_purity: OrdMap<String, f64>,
    pub scoped_mods: Vec<PreflightScopedMod>,
    pub active_companion_count: usize,
    pub has_summon_art: bool,
    pub has_dot_or_free_hit: bool,
}

/// Additive E10 / live-extraction context paired with [`PreflightInput`] in [`analyze_ex`].
#[derive(Debug, Default, Clone)]
pub struct PreflightContext {
    pub held_effects: Vec<String>,
    pub has_protect_counter: bool,
    pub has_heal_effect: bool,
    pub unscoped_stats: OrdMap<String, f64>,
    pub base_stats: OrdMap<String, f64>,
    pub stat_overrides: OrdMap<String, PreflightStatOverride>,
    pub beast_bonded: bool,
    pub companion_source_ids: Vec<String>,
    /// Display names keyed by `source_id` across tree, way, mastery, side-tree, tech, and item sources.
    pub source_names: OrdMap<String, String>,
    /// Positive `healing_pct` attribution bucketed by UI target (`"dao_do"`, `"inventory"`, `"fight"`).
    pub healing_by_target: OrdMap<String, f64>,
}

/// Strip reason for an art eliminated by `only_tag`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PreflightStripReason {
    pub only_tag: String,
    pub source_name: String,
}

/// Padlock entry for an art failing `requires.root_has` or `requires.root_lacks`.
#[derive(Debug, Clone, PartialEq)]
pub struct PreflightRootLock {
    pub art_id: String,
    pub art_name: String,
    pub elem: String,
    pub elem_key: String,
    /// `"root_has"` or `"root_lacks"`.
    pub gate: String,
    /// `1` for `root_has`, `0` for `root_lacks`.
    pub required: i32,
    pub current: f64,
    pub adapted_copy: bool,
}

/// Scoped-mod live match diagnostic (`E9`).
#[derive(Debug, Clone, PartialEq)]
pub struct PreflightScopedMatch {
    pub source_id: String,
    pub stat: String,
    pub scope: Vec<String>,
    pub matched_art_ids: Vec<String>,
    pub matched_art_count: usize,
    pub inactive: bool,
}

/// Complete pure preflight diagnostic output (`E7`, `E8`, `E9`, `E10`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct PreflightReport {
    pub total_art_count: usize,
    pub active_art_ids: Vec<String>,
    pub active_art_count: usize,
    pub active_art_ratio: String,
    pub stripped_art_ids: Vec<String>,
    pub stripped_art_reasons: OrdMap<String, PreflightStripReason>,
    pub root_locked_arts: Vec<PreflightRootLock>,
    pub adapted_art_ids: Vec<String>,
    pub has_zero_offense: bool,
    pub scoped_matches: Vec<PreflightScopedMatch>,
    pub phantom_companion_sources: Vec<String>,
    /// Final effective arts after `art_tag_grant` propagation.
    pub resolved_arts: Vec<PreflightArt>,
    pub stat_overrides: OrdMap<String, PreflightStatOverride>,
    pub item_matches: OrdMap<String, PreflightGroupMatch>,
    pub notable_matches: OrdMap<String, PreflightGroupMatch>,
    /// Resolved display names keyed by `source_id` across all preflight sources (`T-012`).
    pub source_names: OrdMap<String, String>,
    pub dead_healing: bool,
    /// Authoritative effective `healing_pct` evaluated for `dead_healing` (`RC-W5AR1-02`).
    pub healing_pct: f64,
    /// Primary remediation window target when `dead_healing` is true (`"dao_do"`, `"inventory"`, `"fight"`).
    pub dead_healing_target: Option<String>,
    pub coexisting_stance_pairs: Vec<PreflightStancePair>,
    pub stance_clashes: Vec<PreflightStanceClash>,
    pub clock_conflicts: Vec<PreflightClockConflict>,
    pub error_count: usize,
    pub warning_count: usize,
    pub positive_count: usize,
    pub is_clean: bool,
}

/// Runs pure `E7`/`E8`/`E9` build preflight analysis (Mutation Bug #7, commit `64b8fa496`).
#[must_use]
pub fn analyze(input: &PreflightInput) -> PreflightReport {
    analyze_ex(input, &PreflightContext::default())
}

/// Runs full pure `E7`/`E8`/`E9`/`E10` build preflight analysis with additive [`PreflightContext`].
#[must_use]
pub fn analyze_ex(input: &PreflightInput, ctx: &PreflightContext) -> PreflightReport {
    // E7: Apply `art_tag_grant` BEFORE `only_tag` stripping and `E9` scoped-mod matching.
    let resolved_all = apply_art_tag_grants(&input.candidate_arts, &input.art_tag_grants);
    let total_art_count = resolved_all.len();

    let mut stripped_art_ids = Vec::new();
    let mut stripped_art_reasons = OrdMap::new();
    let mut post_only_tag = Vec::new();

    for art in resolved_all {
        let canon_tags: Vec<String> = art
            .tags
            .iter()
            .map(|t| canon_tag(t))
            .filter(|t| !t.is_empty())
            .collect();
        let mut hit_strip: Option<(&str, &str)> = None;
        for (req_tag, src_name) in &input.only_tags {
            let req_canon = canon_tag(req_tag);
            if !req_canon.is_empty() && !canon_tags.iter().any(|t| t == &req_canon) {
                hit_strip = Some((req_tag.as_str(), src_name.as_str()));
                break;
            }
        }
        if let Some((tag, src)) = hit_strip {
            if !stripped_art_ids.contains(&art.id) {
                stripped_art_ids.push(art.id.clone());
            }
            stripped_art_reasons.insert(
                art.id.clone(),
                PreflightStripReason {
                    only_tag: tag.to_owned(),
                    source_name: src.to_owned(),
                },
            );
        } else {
            post_only_tag.push(art);
        }
    }

    // E8: Check both `requires.root_has` (must be > 0) and `requires.root_lacks` (must be <= 0).
    let mut root_locked_arts = Vec::new();
    let mut adapted_art_ids = Vec::new();
    let mut active_arts = Vec::new();

    for art in post_only_tag {
        let mut lock: Option<PreflightRootLock> = None;

        for raw_req in &art.root_has {
            let req_el = raw_req.trim().to_ascii_lowercase();
            if req_el.is_empty() {
                continue;
            }
            let req_canon = canon_tag(&req_el);
            let vk = root_key_by_canon(&req_canon);
            let cur_p = lookup_purity(&input.root_purity, &vk, &req_el, &req_canon);
            if cur_p <= 0.0 {
                if art.adapted_copy {
                    if !adapted_art_ids.contains(&art.id) {
                        adapted_art_ids.push(art.id.clone());
                    }
                } else {
                    lock = Some(PreflightRootLock {
                        art_id: art.id.clone(),
                        art_name: art.name.clone(),
                        elem: req_el,
                        elem_key: vk,
                        gate: "root_has".to_owned(),
                        required: 1,
                        current: cur_p,
                        adapted_copy: false,
                    });
                    break;
                }
            }
        }

        if lock.is_none() {
            for raw_lack in &art.root_lacks {
                let lack_el = raw_lack.trim().to_ascii_lowercase();
                if lack_el.is_empty() {
                    continue;
                }
                let lack_canon = canon_tag(&lack_el);
                let vk = root_key_by_canon(&lack_canon);
                let cur_p = lookup_purity(&input.root_purity, &vk, &lack_el, &lack_canon);
                if cur_p > 0.0 {
                    if art.adapted_copy {
                        if !adapted_art_ids.contains(&art.id) {
                            adapted_art_ids.push(art.id.clone());
                        }
                    } else {
                        lock = Some(PreflightRootLock {
                            art_id: art.id.clone(),
                            art_name: art.name.clone(),
                            elem: lack_el,
                            elem_key: vk,
                            gate: "root_lacks".to_owned(),
                            required: 0,
                            current: cur_p,
                            adapted_copy: false,
                        });
                        break;
                    }
                }
            }
        }

        if let Some(entry) = lock {
            root_locked_arts.push(entry);
        } else {
            active_arts.push(art);
        }
    }

    let active_art_ids: Vec<String> = active_arts.iter().map(|a| a.id.clone()).collect();
    let active_art_count = active_arts.len();
    let active_art_ratio = format!("{active_art_count} / {total_art_count}");
    let offense_count = active_arts
        .iter()
        .filter(|a| a.is_offensive || a.c_art > 0.0 || a.soul_pct > 0.0 || a.soul_part > 0.0)
        .count();
    let art_has_dot_or_free_hit = active_arts.iter().any(|a| {
        a.has_damage_action
            || a.statuses
                .iter()
                .any(|s| s.id.eq_ignore_ascii_case("bleed"))
            || (a.debuff && matches!(canon_tag(&a.element).as_str(), "fire" | "wood"))
    });
    let has_zero_offense =
        offense_count == 0 && !input.has_dot_or_free_hit && !art_has_dot_or_free_hit;
    let has_summon = input.has_summon_art
        || active_arts.iter().any(|a| {
            a.has_summon_action
                || a.tags.iter().any(|t| {
                    matches!(
                        t.trim().to_ascii_lowercase().as_str(),
                        "summon" | "companion"
                    )
                })
        });

    // E9: Scoped mod art matching, group summaries, phantom companion, & dead healing check.
    let mut scoped_matches = Vec::new();
    let mut item_matches: OrdMap<String, PreflightGroupMatch> = OrdMap::new();
    let mut notable_matches: OrdMap<String, PreflightGroupMatch> = OrdMap::new();
    let mut source_names: OrdMap<String, String> = ctx.source_names.clone();
    let mut phantom_companion_sources = Vec::new();
    let mut push_phantom = |src: &str| {
        if input.active_companion_count == 0
            && !has_summon
            && !src.is_empty()
            && !phantom_companion_sources.iter().any(|s| s == src)
        {
            phantom_companion_sources.push(src.to_owned());
        }
    };
    for src in &ctx.companion_source_ids {
        push_phantom(src);
    }
    for (sk, &sv) in ctx.unscoped_stats.iter() {
        if sk.starts_with("companion_") && sv.abs() > 1e-9 {
            push_phantom(&format!("stat:{sk}"));
        }
    }
    for sm in &input.scoped_mods {
        if !sm.source_id.is_empty() && !sm.source_name.trim().is_empty() {
            source_names.insert(sm.source_id.clone(), sm.source_name.clone());
        }
        let is_comp = sm.stat.starts_with("companion_")
            || sm.scope.iter().any(|s| canon_tag(s) == "companion");
        if is_comp {
            push_phantom(&sm.source_id);
            continue;
        }
        if sm.scope.is_empty()
            || matches!(
                sm.stat.as_str(),
                "resist_pct"
                    | "status_resist_pct"
                    | "damage_taken_pct"
                    | "evade_pct"
                    | "block_rating"
                    | "block_pct"
                    | "ward_resist_pct"
                    | "healing_taken_pct"
                    | "soul_res_pct"
                    | "timer_resist_pct"
                    | "convert_pct"
                    | "artifact_attack_pct"
                    | "artifact_defense_pct"
                    | "artifact_power_pct"
                    | "element_affinity_pct"
                    | "artifact_slots"
                    | "free_slots"
            )
            || sm
                .scope
                .iter()
                .any(|s| matches!(canon_tag(s).as_str(), "basic" | "weapon" | "trigger"))
        {
            continue;
        }
        let mut matched_ids = Vec::new();
        for art in &active_arts {
            if art_matches_scope(art, &sm.scope) && !matched_ids.contains(&art.id) {
                matched_ids.push(art.id.clone());
            }
        }
        let cnt = matched_ids.len();
        if sm.source_kind == "item" {
            merge_group_match(
                &mut item_matches,
                &sm.source_id,
                &sm.source_name,
                &matched_ids,
            );
        } else if sm.source_kind == "notable" {
            merge_group_match(
                &mut notable_matches,
                &sm.source_id,
                &sm.source_name,
                &matched_ids,
            );
        }
        scoped_matches.push(PreflightScopedMatch {
            source_id: sm.source_id.clone(),
            stat: sm.stat.clone(),
            scope: sm.scope.clone(),
            matched_art_ids: matched_ids,
            matched_art_count: cnt,
            inactive: cnt == 0,
        });
    }
    let healing_pct = ctx
        .unscoped_stats
        .get("healing_pct")
        .copied()
        .unwrap_or(0.0);
    let heal_art_count = active_arts
        .iter()
        .filter(|a| {
            a.c_heal > 0.0
                || a.has_heal_action
                || a.tags.iter().any(|t| t.trim().eq_ignore_ascii_case("heal"))
        })
        .count();
    let dead_healing = healing_pct >= 10.0 - 1e-6 && heal_art_count == 0 && !ctx.has_heal_effect;
    let dead_healing_target =
        dead_healing.then(|| resolve_dead_healing_target(&ctx.healing_by_target));

    // E10: Dual-stance coexistence, stance_cap, & 9 clock-conflict rules.
    let (coexisting_stance_pairs, stance_clashes, clock_conflicts) =
        detect_stances_and_clocks(&active_arts, input, ctx);

    let mut error_count = 0_usize;
    let mut warning_count = 0_usize;
    let positive_count = coexisting_stance_pairs.len();
    for (_, ov) in ctx.stat_overrides.iter() {
        if ov.severity == "error" {
            error_count += 1;
        } else {
            warning_count += 1;
        }
    }
    if !stripped_art_ids.is_empty() {
        error_count += 1;
    }
    error_count += root_locked_arts.len();
    if has_zero_offense {
        error_count += 1;
    }
    warning_count += scoped_matches.iter().filter(|m| m.inactive).count();
    if !phantom_companion_sources.is_empty()
        || (ctx.beast_bonded && input.active_companion_count == 0 && !has_summon)
    {
        error_count += 1;
    }
    if dead_healing {
        error_count += 1;
    }
    warning_count += stance_clashes.len() + clock_conflicts.len();
    let is_clean = error_count == 0 && warning_count == 0;

    PreflightReport {
        total_art_count,
        active_art_ids,
        active_art_count,
        active_art_ratio,
        stripped_art_ids,
        stripped_art_reasons,
        root_locked_arts,
        adapted_art_ids,
        has_zero_offense,
        scoped_matches,
        phantom_companion_sources,
        resolved_arts: active_arts,
        stat_overrides: ctx.stat_overrides.clone(),
        item_matches,
        notable_matches,
        source_names,
        dead_healing,
        healing_pct,
        dead_healing_target,
        coexisting_stance_pairs,
        stance_clashes,
        clock_conflicts,
        error_count,
        warning_count,
        positive_count,
        is_clean,
    }
}

fn apply_art_tag_grants(
    candidate_arts: &[PreflightArt],
    grants: &[ArtTagGrantRule],
) -> Vec<PreflightArt> {
    if grants.is_empty() {
        return candidate_arts.to_vec();
    }
    let mut out = Vec::with_capacity(candidate_arts.len());
    for src in candidate_arts {
        let mut art = src.clone();
        let el_raw = art.element.trim().to_ascii_lowercase();
        let el_canon = canon_tag(&el_raw);
        let mut lower_tags: Vec<String> = art
            .tags
            .iter()
            .map(|t| t.trim().to_ascii_lowercase())
            .filter(|t| !t.is_empty())
            .collect();
        let mut lower_extra: Vec<String> = art
            .extra_elements
            .iter()
            .map(|e| canon_tag(e))
            .filter(|e| !e.is_empty())
            .collect();
        for rule in grants {
            let if_low = rule.if_tag.trim().to_ascii_lowercase();
            if if_low.is_empty() {
                continue;
            }
            let if_canon = canon_tag(&if_low);
            let matched = (!el_raw.is_empty()
                && (el_raw == if_low || (!el_canon.is_empty() && el_canon == if_canon)))
                || lower_tags
                    .iter()
                    .any(|t| t == &if_low || (!if_canon.is_empty() && canon_tag(t) == if_canon));
            if !matched {
                continue;
            }
            for tag in &rule.add_tags {
                let ts = tag.trim();
                let ts_low = ts.to_ascii_lowercase();
                if ts.is_empty() || lower_tags.iter().any(|t| t == &ts_low) {
                    continue;
                }
                if art.tags.len() >= MAX_CTX_TAGS {
                    break;
                }
                art.tags.push(ts.to_owned());
                lower_tags.push(ts_low);
            }
            if let Some(also) = rule.also_element.as_deref() {
                let also_canon = canon_tag(also);
                if CANON_ELEMENTS.contains(&also_canon.as_str())
                    && !lower_extra.contains(&also_canon)
                {
                    art.extra_elements.push(also_canon.clone());
                    lower_extra.push(also_canon);
                }
            }
        }
        out.push(art);
    }
    out
}

fn lookup_purity(map: &OrdMap<String, f64>, vk: &str, raw: &str, canon: &str) -> f64 {
    map.get(&vk.to_owned())
        .or_else(|| map.get(&raw.to_owned()))
        .or_else(|| map.get(&canon.to_owned()))
        .copied()
        .unwrap_or(0.0)
}

fn merge_group_match(
    dest: &mut OrdMap<String, PreflightGroupMatch>,
    source_id: &str,
    source_name: &str,
    matched_ids: &[String],
) {
    if let Some(cur) = dest.get_mut(source_id) {
        for aid in matched_ids {
            if !cur.matched_art_ids.contains(aid) {
                cur.matched_art_ids.push(aid.clone());
            }
        }
        cur.matched_art_count = cur.matched_art_ids.len();
        cur.inactive = cur.matched_art_ids.is_empty();
    } else {
        let name = if source_name.is_empty() {
            source_id.to_owned()
        } else {
            source_name.to_owned()
        };
        dest.insert(
            source_id.to_owned(),
            PreflightGroupMatch {
                source_id: source_id.to_owned(),
                source_name: name,
                matched_art_ids: matched_ids.to_vec(),
                matched_art_count: matched_ids.len(),
                inactive: matched_ids.is_empty(),
            },
        );
    }
}

fn art_matches_scope(art: &PreflightArt, scope: &[String]) -> bool {
    let bag = art_canon_tag_set(art);
    scope.iter().all(|s| {
        let cs = canon_tag(s);
        bag.contains(&cs)
    })
}

/// Expands runtime tag aliases (`saber <-> sword`, and `heavy <-> slow` for cooldown `>= 5.0s`).
pub(super) fn expand_aliased_tags(bag: &mut Vec<String>, cooldown: f64) {
    let has_saber = bag.iter().any(|t| t == "saber");
    let has_sword = bag.iter().any(|t| t == "sword");
    if has_saber && !has_sword {
        bag.push("sword".to_owned());
    } else if has_sword && !has_saber {
        bag.push("saber".to_owned());
    }
    if cooldown >= 5.0 - 1e-9 {
        let has_heavy = bag.iter().any(|t| t == "heavy");
        let has_slow = bag.iter().any(|t| t == "slow");
        if has_heavy && !has_slow {
            bag.push("slow".to_owned());
        } else if has_slow && !has_heavy {
            bag.push("heavy".to_owned());
        }
    }
}

fn resolve_dead_healing_target(by_target: &OrdMap<String, f64>) -> String {
    let mut best: Option<(&str, f64)> = None;
    for target in ["dao_do", "inventory", "fight"] {
        let val = by_target.get(target).copied().unwrap_or(0.0);
        if val.is_finite() && val > 1e-9 && best.is_none_or(|(_, b)| val > b + 1e-9) {
            best = Some((target, val));
        }
    }
    best.map_or_else(|| "dao_do".to_owned(), |(t, _)| t.to_owned())
}
