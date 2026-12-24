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
    /// Human/source label (`"Trait: <name>"`).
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
    /// Trait ID -> plain/scoped modifiers (non-tiered traits).
    pub mods: OrdMap<String, Vec<TraitModDef>>,
    /// Trait ID -> tier index (`0..`) -> modifiers (tiered talent traits).
    pub talent_tiers: OrdMap<String, Vec<Vec<TraitModDef>>>,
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
                let tier = usize::try_from(t.tier.max(0)).ok();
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
    }
    for raw in &person.traits {
        let val = DataVal::from_json(raw);
        if let Some(id) = val.as_str()
            && !id.is_empty()
            && !out.iter().any(|(existing, _)| existing == id)
        {
            out.push((id.to_owned(), None));
        }
    }
    out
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
        let label = resolve_trait_name(gd, effects, &tid);
        let source = format!("Trait: {label}");
        let defs = match tier {
            Some(ti) => effects
                .talent_tiers
                .get(&tid)
                .and_then(|tiers| tiers.get(ti)),
            None => effects.mods.get(&tid),
        };
        let Some(defs) = defs else {
            continue;
        };
        for m in defs {
            let scope = resolve_scope(&m.scope, top_el);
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
                .and_then(|tiers| tiers.get(ti)),
            None => effects.mods.get(&tid),
        };
        let Some(defs) = defs else {
            continue;
        };
        for m in defs {
            out.push((m.stat.clone(), m.value, resolve_scope(&m.scope, top_el)));
        }
    }
    out
}

fn resolve_scope(raw: &[String], top_el: Option<&'static str>) -> Vec<String> {
    raw.iter()
        .filter_map(|tag| {
            if tag == "own_top_element" {
                top_el.map(str::to_owned)
            } else {
                Some(tag.clone())
            }
        })
        .collect()
}

fn resolve_trait_name(gd: &GameData, effects: &TraitEffects, tid: &str) -> String {
    if let Some(name) = effects.names.get(&tid.to_owned())
        && !name.is_empty()
    {
        return name.clone();
    }
    if let Some(id) = gd.traits.id_of(tid)
        && let Some(t) = gd.traits.get(id)
        && !t.name.is_empty()
    {
        return t.name.clone();
    }
    tid.to_owned()
}
