//! Pure NPC trait extraction, compatibility checks, and stat modifier emission.

use sim_core::OrdMap;
use sim_data::{DataVal, GameData, PersonRecord};

use super::linh_can::LinhCan;

/// Canonical base-element tie-break order for `own_top_element` trait scopes.
pub const BASE_ELEMENT_ORDER: &[&str] = &["kim", "moc", "thuy", "hoa", "tho"];

/// All ten trait categories across NPC Traits v1 + v2.
pub const ALL_KINDS: &[&str] = &[
    "personality",
    "callings",
    "fate",
    "gained",
    "upbringing",
    "talent",
    "path",
    "lifestyle",
    "health",
    "coping",
];

/// Returns the v1 Vietnamese `KIND_LABELS` prefix for trait category `kind` (`npc_traits.gd:14-25`).
#[must_use]
pub fn kind_label(kind: &str) -> &'static str {
    match kind {
        "personality" => "Tính tình",
        "callings" => "Nghề nghiệp",
        "fate" => "Bẩm sinh",
        "gained" => "Hậu thiên",
        "upbringing" => "Xuất thân",
        "talent" => "Thiên phú",
        "path" => "Tu hành",
        "lifestyle" => "Thú vui",
        "health" => "Thương bệnh",
        "coping" => "Ứng phó",
        _ => "Đặc tính",
    }
}

/// Single pre-parsed stat modifier attached to a trait definition or tier.
#[derive(Debug, Clone, PartialEq)]
pub struct TraitModDef {
    /// Target stat key.
    pub stat: String,
    /// Modifier value.
    pub value: f64,
    /// Optional scope tags (`["own_top_element"]`, `["hoa"]`, etc.).
    pub scope: Vec<String>,
}

/// Resolved trait stat row emitted into a [`super::stat_sheet::StatSheet`].
#[derive(Debug, Clone, PartialEq)]
pub struct TraitRow {
    /// Human/source label (`"<KIND_LABEL>: <name>"`, e.g. `"Tính tình: <name>"`).
    pub source: String,
    /// Stat key.
    pub stat: String,
    /// Numeric value.
    pub value: f64,
    /// Resolved scope tags.
    pub scope: Vec<String>,
}

/// Registry of trait modifier definitions and opposed pairs injected into pure trait checks.
#[derive(Debug, Default, Clone)]
pub struct TraitEffects {
    /// Trait ID -> display name.
    pub names: OrdMap<String, String>,
    /// Trait ID -> category kind slug (`"personality"`, `"talent"`, etc.).
    pub kinds: OrdMap<String, String>,
    /// Trait ID -> plain/scoped modifiers (non-tiered traits).
    pub mods: OrdMap<String, Vec<TraitModDef>>,
    /// Trait ID -> tier index (`0..`) -> modifiers (tiered talent traits).
    pub talent_tiers: OrdMap<String, Vec<Vec<TraitModDef>>>,
    /// Trait ID -> tier index (`0..`) -> localized display name (tiered talent traits).
    pub talent_tier_names: OrdMap<String, Vec<String>>,
    /// Symmetric opposed trait pairs `(a, b)`.
    pub opposed_pairs: Vec<(String, String)>,
}

impl TraitEffects {
    /// Returns `true` when `a` and `b` are explicitly incompatible/opposed.
    #[must_use]
    pub fn are_opposed(&self, a: &str, b: &str) -> bool {
        self.opposed_pairs
            .iter()
            .any(|(x, y)| (x == a && y == b) || (x == b && y == a))
    }
}

/// Extracts held `(trait_id, optional_tier)` pairs from a [`PersonRecord`] in deterministic order.
#[must_use]
pub fn held_traits(person: &PersonRecord) -> Vec<(String, Option<usize>)> {
    let mut out = Vec::new();
    if let Some(nt) = &person.npc_traits {
        for id in &nt.personality {
            if !id.is_empty() {
                out.push((id.clone(), None));
            }
        }
        if let Some(id) = nt.calling.as_deref()
            && !id.is_empty()
        {
            out.push((id.to_owned(), None));
        }
        for id in &nt.fate {
            if !id.is_empty() {
                out.push((id.clone(), None));
            }
        }
        for g in &nt.gained {
            if !g.id.is_empty() {
                out.push((g.id.clone(), None));
            }
        }
        if let Some(id) = nt.upbringing.as_deref()
            && !id.is_empty()
        {
            out.push((id.to_owned(), None));
        }
        for t in &nt.talent {
            if !t.id.is_empty() {
                // `traits.json` stores `tiers` 0-indexed while `npc_traits.talent[].tier` is 1-based (v1 `npc_traits.gd:2189`).
                let tier = if t.tier >= 1 {
                    Some((t.tier - 1) as usize)
                } else {
                    Some(0)
                };
                out.push((t.id.clone(), tier));
            }
        }
        for id in &nt.path {
            if !id.is_empty() {
                out.push((id.clone(), None));
            }
        }
        if let Some(id) = nt.lifestyle.as_deref()
            && !id.is_empty()
        {
            out.push((id.to_owned(), None));
        }
        for id in &nt.health {
            if !id.is_empty() {
                out.push((id.clone(), None));
            }
        }
        if let Some(c) = &nt.coping
            && !c.id.is_empty()
        {
            out.push((c.id.clone(), None));
        }
    } else {
        for raw in &person.traits {
            let val = DataVal::from_json(raw);
            if let Some(id) = val.as_str()
                && !id.is_empty()
                && !out.iter().any(|(existing, _)| existing == id)
            {
                out.push((id.to_owned(), None));
            }
        }
    }
    out
}

/// Builds a full [`TraitEffects`] registry directly from loaded `gd.traits` and `gd.traits_meta`.
///
/// Parses `boon`, `cost`, `rows`, tiered `talent` definitions (`talent` stat map + `rows`),
/// per-trait `opposed` references, and global `traits_meta.opposed_v2` exclusions.
#[must_use]
pub fn effects_from_game_data(gd: &GameData) -> TraitEffects {
    let mut out = TraitEffects::default();
    let mut seen_opposed: Vec<(String, String)> = Vec::new();
    let mut personality_sets: OrdMap<i64, Vec<String>> = OrdMap::new();
    let mut fate_pairs: OrdMap<String, Vec<String>> = OrdMap::new();
    let push_opposed = |pairs: &mut Vec<(String, String)>, a: &str, b: &str| {
        if a.is_empty() || b.is_empty() || a == b {
            return;
        }
        let exists = pairs
            .iter()
            .any(|(x, y)| (x == a && y == b) || (x == b && y == a));
        if !exists {
            pairs.push((a.to_owned(), b.to_owned()));
        }
    };

    for (_, _, t) in gd.traits.iter() {
        let display = if !t.name_vi.is_empty() {
            t.name_vi.clone()
        } else if !t.name.is_empty() {
            t.name.clone()
        } else {
            t.id.clone()
        };
        out.names.insert(t.id.clone(), display);
        if !t.category.is_empty() {
            out.kinds.insert(t.id.clone(), t.category.clone());
        }

        if t.category == "talent" {
            if let Some(tiers_val) = t.fields.get("tiers").and_then(DataVal::as_list) {
                let mut parsed_tiers = Vec::with_capacity(tiers_val.len());
                for tv in tiers_val {
                    let mut tier_mods = Vec::new();
                    if let Some(tmap) = tv.get("talent").and_then(DataVal::as_map) {
                        for (stat, val) in tmap.iter() {
                            if let Some(num) = val.as_f64()
                                && num != 0.0
                            {
                                tier_mods.push(TraitModDef {
                                    stat: stat.clone(),
                                    value: num,
                                    scope: Vec::new(),
                                });
                            }
                        }
                    }
                    if let Some(rows) = tv.get("rows").and_then(DataVal::as_list) {
                        parse_mod_rows(rows, &mut tier_mods);
                    }
                    parsed_tiers.push(tier_mods);
                }
                out.talent_tiers.insert(t.id.clone(), parsed_tiers);
            }
            if let Some(names_val) = t
                .fields
                .get("tier_names_vi")
                .or_else(|| t.fields.get("tier_names"))
                .and_then(DataVal::as_list)
            {
                let tier_names: Vec<String> = names_val
                    .iter()
                    .filter_map(DataVal::as_str)
                    .map(str::to_owned)
                    .collect();
                if !tier_names.is_empty() {
                    out.talent_tier_names.insert(t.id.clone(), tier_names);
                }
            }
        } else {
            let mut mods = Vec::new();
            parse_mod_rows(&t.boon, &mut mods);
            parse_mod_rows(&t.cost, &mut mods);
            parse_mod_rows(&t.rows, &mut mods);
            if !mods.is_empty() {
                if let Some(existing) = out.mods.get_mut(&t.id) {
                    existing.extend(mods);
                } else {
                    out.mods.insert(t.id.clone(), mods);
                }
            }
        }

        for opp in &t.opposed {
            push_opposed(&mut seen_opposed, &t.id, opp);
        }
        if t.category == "personality"
            && let Some(set_id) = t.fields.get("set").and_then(DataVal::as_i64)
            && set_id >= 0
        {
            match personality_sets.get_mut(&set_id) {
                Some(ids) => {
                    if !ids.iter().any(|x| x == &t.id) {
                        ids.push(t.id.clone());
                    }
                }
                None => {
                    personality_sets.insert(set_id, vec![t.id.clone()]);
                }
            }
        }
        if t.category == "fate"
            && let Some(pair_key) = t.fields.get("pair").and_then(DataVal::as_str)
            && !pair_key.is_empty()
        {
            let pk = pair_key.to_owned();
            match fate_pairs.get_mut(&pk) {
                Some(ids) => {
                    if !ids.iter().any(|x| x == &t.id) {
                        ids.push(t.id.clone());
                    }
                }
                None => {
                    fate_pairs.insert(pk, vec![t.id.clone()]);
                }
            }
        }
    }

    for (_, ids) in personality_sets.iter() {
        for i in 0..ids.len() {
            for j in (i + 1)..ids.len() {
                let (a, b) = (ids[i].as_str(), ids[j].as_str());
                if (a == "callous" && b == "cruel") || (a == "cruel" && b == "callous") {
                    continue;
                }
                push_opposed(&mut seen_opposed, a, b);
            }
        }
    }
    for (_, ids) in fate_pairs.iter() {
        for i in 0..ids.len() {
            for j in (i + 1)..ids.len() {
                push_opposed(&mut seen_opposed, &ids[i], &ids[j]);
            }
        }
    }

    for pair in &gd.traits_meta.opposed_v2 {
        if pair.len() >= 2 {
            push_opposed(&mut seen_opposed, &pair[0], &pair[1]);
        }
    }
    out.opposed_pairs = seen_opposed;
    out
}

/// Checks whether adding `candidate` is compatible with `existing` traits using `gd.traits` exclusions.
#[must_use]
pub fn are_compatible_gd(gd: &GameData, existing: &[String], candidate: &str) -> bool {
    let te = effects_from_game_data(gd);
    are_compatible(&te, existing, candidate)
}

fn parse_mod_rows(rows: &[DataVal], out: &mut Vec<TraitModDef>) {
    for row in rows {
        let Some(stat) = row.get("stat").and_then(DataVal::as_str) else {
            continue;
        };
        let Some(value) = row.get("value").and_then(DataVal::as_f64) else {
            continue;
        };
        if stat.is_empty() || value == 0.0 || !value.is_finite() {
            continue;
        }
        let scope = match row.get("scope") {
            Some(DataVal::List(list)) => list
                .iter()
                .filter_map(DataVal::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .collect(),
            Some(DataVal::Str(s)) if !s.is_empty() => vec![s.clone()],
            _ => Vec::new(),
        };
        out.push(TraitModDef {
            stat: stat.to_owned(),
            value,
            scope,
        });
    }
}

/// Checks whether adding `candidate` is compatible with `existing` traits using `effects`.
#[must_use]
pub fn are_compatible(effects: &TraitEffects, existing: &[String], candidate: &str) -> bool {
    !existing
        .iter()
        .any(|held| held == candidate || effects.are_opposed(held, candidate))
}

/// Resolves `own_top_element` using [`BASE_ELEMENT_ORDER`] tie-breaking.
#[must_use]
pub fn own_top_element(lc: &LinhCan) -> Option<&'static str> {
    let mut best: Option<(&'static str, f64)> = None;
    for el in BASE_ELEMENT_ORDER {
        if lc.elements.contains_key(&(*el).to_owned()) {
            let p = lc.purity(el);
            match best {
                None => best = Some((el, p)),
                Some((_, bp)) if p > bp => best = Some((el, p)),
                _ => {}
            }
        }
    }
    best.map(|(el, _)| el)
}

/// Expands all held traits on `person` into attributed [`TraitRow`]s for full Breakdown mode.
#[must_use]
pub fn add_mods(
    gd: &GameData,
    person: &PersonRecord,
    effects: &TraitEffects,
    lc: &LinhCan,
) -> Vec<TraitRow> {
    let mut rows = Vec::new();
    let top_el = own_top_element(lc);
    for (tid, tier) in held_traits(person) {
        let clamped_tier = tier.map(|ti| {
            effects
                .talent_tiers
                .get(&tid)
                .map_or(ti, |tiers| ti.min(tiers.len().saturating_sub(1)))
        });
        let label = clamped_tier
            .and_then(|ti| {
                effects
                    .talent_tier_names
                    .get(&tid)
                    .and_then(|names| names.get(ti))
                    .filter(|s| !s.is_empty())
                    .cloned()
            })
            .unwrap_or_else(|| resolve_trait_name(gd, effects, &tid));
        let kind_str = if tier.is_some() {
            "talent"
        } else {
            effects
                .kinds
                .get(&tid)
                .map(String::as_str)
                .unwrap_or_else(|| resolve_trait_kind(gd, &tid))
        };
        let source = format!("{}: {label}", kind_label(kind_str));
        let defs = match tier {
            Some(ti) => effects
                .talent_tiers
                .get(&tid)
                .and_then(|tiers| tiers.get(ti.min(tiers.len().saturating_sub(1)))),
            None => effects.mods.get(&tid),
        };
        let Some(defs) = defs else {
            continue;
        };
        for m in defs {
            let Some(scope) = resolve_scope(&m.scope, top_el) else {
                continue;
            };
            rows.push(TraitRow {
                source: source.clone(),
                stat: m.stat.clone(),
                value: m.value,
                scope,
            });
        }
    }
    rows
}

/// Emits `(stat, value, resolved_scope)` tuples for numeric-mode sheet assembly.
#[must_use]
pub fn add_mods_numeric(
    person: &PersonRecord,
    effects: &TraitEffects,
    lc: &LinhCan,
) -> Vec<(String, f64, Vec<String>)> {
    let mut out = Vec::new();
    let top_el = own_top_element(lc);
    for (tid, tier) in held_traits(person) {
        let defs = match tier {
            Some(ti) => effects
                .talent_tiers
                .get(&tid)
                .and_then(|tiers| tiers.get(ti.min(tiers.len().saturating_sub(1)))),
            None => effects.mods.get(&tid),
        };
        let Some(defs) = defs else {
            continue;
        };
        for m in defs {
            if let Some(scope) = resolve_scope(&m.scope, top_el) {
                out.push((m.stat.clone(), m.value, scope));
            }
        }
    }
    out
}

/// Resolves `own_top_element` in a trait row's scope.
///
/// Returns `None` when the row names it but the root has no base element (pure variant roots):
/// the row is omitted, never widened to an unscoped bonus (rule 7, AC-NT-54).
fn resolve_scope(raw: &[String], top_el: Option<&'static str>) -> Option<Vec<String>> {
    raw.iter()
        .map(|tag| {
            if tag == "own_top_element" {
                top_el.map(str::to_owned)
            } else {
                Some(tag.clone())
            }
        })
        .collect()
}

fn resolve_trait_name(gd: &GameData, effects: &TraitEffects, tid: &str) -> String {
    if let Some(name) = effects.names.get(tid)
        && !name.is_empty()
    {
        return name.clone();
    }
    for (_, _, t) in gd.traits.iter() {
        if t.id == tid {
            if !t.name_vi.is_empty() {
                return t.name_vi.clone();
            }
            if !t.name.is_empty() {
                return t.name.clone();
            }
        }
    }
    tid.to_owned()
}

fn resolve_trait_kind<'a>(gd: &'a GameData, tid: &str) -> &'a str {
    for (_, _, t) in gd.traits.iter() {
        if t.id == tid && !t.category.is_empty() {
            return t.category.as_str();
        }
    }
    ""
}
