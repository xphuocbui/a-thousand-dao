//! Pure build preflight analyzer mirroring `build_preflight_analyzer.gd`.
//!
//! Includes full `art_tag_grant` propagation, `only_tag` compile-time art stripping,
//! and BOTH `requires.root_has` and `requires.root_lacks` padlocks (Mutation Bug #7, `64b8fa496`).

use sim_core::OrdMap;

/// Maximum context tags allowed on one art during `art_tag_grant` propagation.
pub const MAX_CTX_TAGS: usize = 16;

const CANON_ELEMENTS: &[&str] = &[
    "kim", "moc", "thuy", "hoa", "tho", "loi", "quang", "bang", "am", "phong",
];

/// Canonicalizes an element or tag synonym to its lower-case canonical key.
#[must_use]
pub fn canon_tag(raw: &str) -> String {
    let low = raw.trim().to_ascii_lowercase();
    match low.as_str() {
        "metal" | "kim" => "kim".to_owned(),
        "wood" | "moc" => "moc".to_owned(),
        "water" | "thuy" => "thuy".to_owned(),
        "fire" | "hoa" => "hoa".to_owned(),
        "earth" | "tho" => "tho".to_owned(),
        "thunder" | "lightning" | "loi" => "loi".to_owned(),
        "light" | "quang" => "quang".to_owned(),
        "ice" | "cold" | "frost" | "bang" => "bang".to_owned(),
        "dark" | "am" => "am".to_owned(),
        "wind" | "phong" => "phong".to_owned(),
        other => other.to_owned(),
    }
}

/// Maps English or Vietnamese root synonyms to canonical `linh_can` keys (`_ROOT_KEY_BY_CANON`).
#[must_use]
pub fn root_key_by_canon(raw: &str) -> String {
    canon_tag(raw)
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

/// Pure input bundle for [`analyze`].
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
    pub has_dot_or_free_hit: bool,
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
    pub matched_art_ids: Vec<String>,
    pub matched_art_count: usize,
}

/// Complete pure preflight diagnostic output (`E7`, `E8`, `E9`).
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
}

/// Runs pure `E7`/`E8`/`E9` build preflight analysis (Mutation Bug #7, commit `64b8fa496`).
#[must_use]
pub fn analyze(input: &PreflightInput) -> PreflightReport {
    // E7: Apply `art_tag_grant` BEFORE `only_tag` stripping and `E9` scoped-mod matching.
    let resolved_all = apply_art_tag_grants(&input.candidate_arts, &input.art_tag_grants);
    let total_art_count = resolved_all.len();

    let mut stripped_art_ids = Vec::new();
    let mut stripped_art_reasons = OrdMap::new();
    let mut post_only_tag = Vec::new();

    for art in resolved_all {
        let lower_tags: Vec<String> = art
            .tags
            .iter()
            .map(|t| t.trim().to_ascii_lowercase())
            .collect();
        let mut hit_strip: Option<(&str, &str)> = None;
        for (req_tag, src_name) in &input.only_tags {
            let req_low = req_tag.trim().to_ascii_lowercase();
            if !req_low.is_empty() && !lower_tags.iter().any(|t| t == &req_low) {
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
    let offense_count = active_arts.iter().filter(|a| a.is_offensive).count();
    let has_zero_offense = offense_count == 0 && !input.has_dot_or_free_hit;

    // E9: Scoped mod art matching & phantom companion check.
    let mut scoped_matches = Vec::new();
    let mut phantom_companion_sources = Vec::new();
    for sm in &input.scoped_mods {
        let is_comp = sm.stat.starts_with("companion_")
            || sm.scope.iter().any(|s| canon_tag(s) == "companion");
        if is_comp {
            if input.active_companion_count == 0
                && !phantom_companion_sources.contains(&sm.source_id)
            {
                phantom_companion_sources.push(sm.source_id.clone());
            }
            continue;
        }
        if sm.scope.is_empty()
            || matches!(
                sm.stat.as_str(),
                "resist_pct" | "status_resist_pct" | "convert_pct"
            )
        {
            continue;
        }
        let mut matched_ids = Vec::new();
        for art in &active_arts {
            if art_matches_scope(art, &sm.scope) {
                matched_ids.push(art.id.clone());
            }
        }
        let cnt = matched_ids.len();
        scoped_matches.push(PreflightScopedMatch {
            source_id: sm.source_id.clone(),
            stat: sm.stat.clone(),
            matched_art_ids: matched_ids,
            matched_art_count: cnt,
        });
    }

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
                || lower_tags.iter().any(|t| t == &if_low);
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

fn art_matches_scope(art: &PreflightArt, scope: &[String]) -> bool {
    let mut bag: Vec<String> = Vec::new();
    let el = canon_tag(&art.element);
    if !el.is_empty() {
        bag.push(el);
    }
    for ex in &art.extra_elements {
        let c = canon_tag(ex);
        if !c.is_empty() && !bag.contains(&c) {
            bag.push(c);
        }
    }
    for t in &art.tags {
        let c = canon_tag(t);
        if !c.is_empty() && !bag.contains(&c) {
            bag.push(c);
        }
    }
    scope.iter().all(|s| {
        let cs = canon_tag(s);
        bag.contains(&cs)
    })
}
