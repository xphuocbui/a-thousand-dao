//! Shared authored artifact, named relic, diagram manual, and catalogue item construction
//! (`RC4A-P1-03`, `RC4A-P2-09`, `RC4A-P2-10`), extracted from `events::effects_items` to keep
//! every file `<= 780` LOC and eliminate ad-hoc `ItemRecord` stubs across events, scripted
//! events, and cast-life scenarios.

use serde_json::{Value, json};
use sim_core::{GodotPcg32, IdKey, ItemId, OrdMap, PersonId, gmath};
use sim_data::{DataVal, GameData, ItemRecord, NamedItemDef};
use sim_rules::crafting::refinery::{artifact_affix_count_for_grade, roll_affixes_for_element_gd};
use sim_state::WorldDb;

use crate::events::convert::dataval_to_json;

const BASE_ELEMENTS: [&str; 5] = ["kim", "moc", "thuy", "hoa", "tho"];

/// Specification for constructing a real artifact or named relic item.
#[derive(Debug, Default, Clone, Copy)]
pub(crate) struct AuthoredArtifactSpec<'a> {
    /// Named relic ID from `items_named.json`, if any.
    pub(crate) named: Option<&'a str>,
    /// Artifact base slug from `items_artifacts.json`, if any.
    pub(crate) base: Option<&'a str>,
    /// Optional explicit element (`"none"` clears element).
    pub(crate) element: Option<&'a str>,
    /// Artifact grade index (`0..=4`).
    pub(crate) grade: Option<i64>,
    /// Artifact realm tier (`0..=4`).
    pub(crate) tier: Option<i64>,
    /// Optional English display name override.
    pub(crate) name_en: Option<&'a str>,
    /// Optional Vietnamese display name override.
    pub(crate) name_vi: Option<&'a str>,
    /// Marks `ItemRecord::authored_scripted = Some(true)`.
    pub(crate) authored_scripted: bool,
    /// When `true` and `gd.items_artifacts.bases` is non-empty, unknown/missing explicit `base`
    /// refuses insertion instead of fabricating a stub (`RC4A-P2-09`).
    pub(crate) require_valid_base: bool,
}

fn find_artifact_base<'a>(gd: &'a GameData, base_id: &str) -> Option<&'a DataVal> {
    gd.items_artifacts
        .bases
        .iter()
        .find(|b| b.get("id").and_then(DataVal::as_str) == Some(base_id))
}

fn grade_mults(gd: Option<&GameData>, g_idx: usize) -> (i64, f64, f64) {
    const DEF_PM: [f64; 5] = [1.0, 1.3, 1.7, 2.2, 3.0];
    const DEF_VM: [f64; 5] = [1.0, 1.35, 1.9, 2.8, 4.0];
    let idx = g_idx.min(4);
    if let Some(g) = gd.and_then(|d| d.items_artifacts.grades.get(idx)) {
        let rank = g
            .get("rank")
            .and_then(DataVal::as_i64)
            .unwrap_or(idx as i64);
        let pm = g
            .get("power_mult")
            .and_then(DataVal::as_f64)
            .unwrap_or(DEF_PM[idx]);
        let vm = g
            .get("value_mult")
            .and_then(DataVal::as_f64)
            .unwrap_or(DEF_VM[idx]);
        return (rank, pm, vm);
    }
    (idx as i64, DEF_PM[idx], DEF_VM[idx])
}

fn tier_scales(gd: Option<&GameData>, t_idx: usize) -> (f64, f64) {
    const DEF_PS: [f64; 5] = [1.0, 10.0, 100.0, 1_000.0, 10_000.0];
    const DEF_VS: [f64; 5] = [1.0, 8.0, 60.0, 400.0, 3000.0];
    let idx = t_idx.min(4);
    if let Some(t) = gd.and_then(|d| d.items_artifacts.tiers.get(idx)) {
        let ps = t
            .get("power_scale")
            .and_then(DataVal::as_f64)
            .unwrap_or(DEF_PS[idx]);
        let vs = t
            .get("value_scale")
            .and_then(DataVal::as_f64)
            .unwrap_or(DEF_VS[idx]);
        return (ps, vs);
    }
    (DEF_PS[idx], DEF_VS[idx])
}

pub(crate) fn is_named_unique(gd: &GameData, ndef: &NamedItemDef) -> bool {
    if ndef.unique {
        return true;
    }
    let rar_off = gd
        .items_artifacts
        .named
        .get("rarity_offset")
        .and_then(DataVal::as_i64)
        .unwrap_or(1);
    let uniq_min = gd
        .items_artifacts
        .named
        .get("unique_rarity_min")
        .and_then(DataVal::as_i64)
        .unwrap_or(5);
    i64::from(ndef.grade) + rar_off >= uniq_min
}

fn base_stats_from_gd(
    gd: Option<&GameData>,
    base_id: &str,
) -> (f64, f64, f64, Vec<String>, String) {
    if let Some(b) = gd.and_then(|d| find_artifact_base(d, base_id)) {
        let atk = b.get("attack").and_then(DataVal::as_f64).unwrap_or(10.0);
        let def = b.get("defense").and_then(DataVal::as_f64).unwrap_or(0.0);
        let bv = b
            .get("base_value")
            .and_then(DataVal::as_f64)
            .unwrap_or(80.0);
        let roles: Vec<String> = b
            .get("roles")
            .and_then(DataVal::as_list)
            .map(|l| {
                l.iter()
                    .filter_map(DataVal::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_default();
        let name = b
            .get("name")
            .and_then(DataVal::as_str)
            .unwrap_or(base_id)
            .to_owned();
        return (atk, def, bv, roles, name);
    }
    (12.0, 4.0, 80.0, Vec::new(), base_id.to_owned())
}

fn dataval_id_list(entries: &[DataVal]) -> Option<Value> {
    if entries.is_empty() {
        return None;
    }
    let vals: Vec<Value> = entries
        .iter()
        .filter_map(|e| {
            e.as_str()
                .or_else(|| e.get("id").and_then(DataVal::as_str))
                .filter(|s| !s.is_empty())
                .map(|s| Value::String(s.to_owned()))
        })
        .collect();
    (!vals.is_empty()).then_some(Value::Array(vals))
}

/// Constructs and inserts a real artifact or named relic item with valid `base`,
/// tier/grade-scaled `attack`/`defense`/`value`, and rolled affixes or named modifiers
/// (`RC4A-P1-03`, `RC4A-P2-09`, `RC4A-P2-10`).
pub(crate) fn build_authored_artifact_item(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    rng: &mut GodotPcg32,
    owner: PersonId,
    spec: &AuthoredArtifactSpec<'_>,
    realm: i64,
) -> Option<ItemId> {
    let tier_idx = spec.tier.unwrap_or(realm).clamp(0, 4) as usize;
    let (power_scale, value_scale) = tier_scales(gd, tier_idx);

    if let Some(nid) = spec.named.filter(|s| !s.is_empty()) {
        if let Some(d) = gd
            && let Some(ndef) = d.named_items.get_by_key(nid)
        {
            let uniq = is_named_unique(d, ndef);
            if uniq {
                let exists = db.items_by_named().iter().any(|&ex_id| {
                    db.items
                        .get(ex_id)
                        .is_some_and(|it| it.named.as_deref() == Some(ndef.id.as_str()))
                });
                if exists {
                    return None;
                }
            }
            let base_id = if !ndef.base.is_empty() {
                ndef.base.clone()
            } else {
                spec.base
                    .filter(|s| !s.is_empty())
                    .unwrap_or("phi_kiem")
                    .to_owned()
            };
            let g_idx = (ndef.grade as usize).min(4);
            let (grade_rank, power_mult, value_mult) = grade_mults(Some(d), g_idx);
            let (b_atk, b_def, b_val, _, _) = base_stats_from_gd(Some(d), &base_id);
            let scale = power_mult * power_scale;
            let value = gmath::round(b_val * value_mult * value_scale).max(1.0);
            let modifiers = (!ndef.modifiers.is_empty()).then(|| {
                Value::Array(
                    ndef.modifiers
                        .iter()
                        .map(|m| {
                            let mut obj = serde_json::Map::new();
                            obj.insert("key".to_owned(), Value::String(m.key.clone()));
                            obj.insert("value".to_owned(), json!(m.value));
                            if !m.scope.is_empty() {
                                obj.insert(
                                    "scope".to_owned(),
                                    Value::Array(
                                        m.scope.iter().cloned().map(Value::String).collect(),
                                    ),
                                );
                            }
                            Value::Object(obj)
                        })
                        .collect(),
                )
            });
            let effects = (!ndef.effects.is_empty())
                .then(|| Value::Array(ndef.effects.iter().map(dataval_to_json).collect()));
            let wards = (!ndef.wards.is_empty()).then(|| {
                Value::Array(
                    ndef.wards
                        .iter()
                        .filter(|w| !w.id.is_empty())
                        .map(|w| Value::String(w.id.clone()))
                        .collect(),
                )
            });
            let display = spec
                .name_en
                .or(spec.name_vi)
                .filter(|s| !s.is_empty())
                .unwrap_or(&ndef.name)
                .to_owned();
            let iid = ItemId::from_raw(db.alloc_id("items"))?;
            let elem = (!ndef.element.is_empty()).then(|| ndef.element.clone());
            db.upsert_item(
                iid,
                ItemRecord {
                    id: iid.to_string(),
                    owner_id: Some(owner.to_string()),
                    kind: Some("artifact".to_owned()),
                    template_id: Some(ndef.id.clone()),
                    base: Some(base_id),
                    named: Some(ndef.id.clone()),
                    unique: Some(uniq),
                    element: elem,
                    grade: Some(grade_rank),
                    tier: Some(tier_idx as i64),
                    attack: Some(b_atk * scale),
                    defense: Some(b_def * scale),
                    affixes: Some(Value::Array(Vec::new())),
                    modifiers,
                    effects,
                    arts: dataval_id_list(&ndef.arts),
                    wards,
                    reserve_arts: dataval_id_list(&ndef.reserve_arts),
                    name: Some(display),
                    name_en: spec.name_en.map(str::to_owned),
                    name_vi: spec.name_vi.map(str::to_owned),
                    authored_scripted: spec.authored_scripted.then_some(true),
                    qty: Some(1.0),
                    value: Some(value),
                    ..ItemRecord::default()
                },
            );
            return Some(iid);
        }
        if gd.is_some_and(|d| !d.named_items.is_empty()) {
            return None;
        }
    }

    let base_id = if let Some(b) = spec.base.filter(|s| !s.is_empty()) {
        let valid_in_gd = gd.is_none_or(|d| {
            d.items_artifacts.bases.is_empty()
                || find_artifact_base(d, b).is_some()
                || d.combat_bases.get_by_key(b).is_some()
        });
        if !valid_in_gd && spec.require_valid_base {
            return None;
        }
        b.to_owned()
    } else if spec.require_valid_base && gd.is_some_and(|d| !d.items_artifacts.bases.is_empty()) {
        return None;
    } else if let Some(d) = gd
        && !d.items_artifacts.bases.is_empty()
    {
        let pool: Vec<&str> = d
            .items_artifacts
            .bases
            .iter()
            .filter_map(|b| b.get("id").and_then(DataVal::as_str))
            .collect();
        if pool.is_empty() {
            "phi_kiem".to_owned()
        } else {
            pool[rng.rand_bounded(pool.len() as u32) as usize].to_owned()
        }
    } else {
        "phi_kiem".to_owned()
    };

    let g_idx = spec.grade.unwrap_or(1).clamp(0, 4) as usize;
    let (grade_rank, power_mult, value_mult) = grade_mults(gd, g_idx);
    let (b_atk, b_def, b_val, roles, b_name) = base_stats_from_gd(gd, &base_id);
    let scale = power_mult * power_scale;
    let value = gmath::round(b_val * value_mult * value_scale).max(1.0);

    let eff_elem: String = match spec.element {
        Some("none") => String::new(),
        Some(el) if !el.is_empty() => el.to_owned(),
        _ => {
            let chance = gd.map_or(0.0, |d| d.items_artifacts.element_chance);
            if chance > 0.0 && f64::from(rng.randf()) < chance {
                BASE_ELEMENTS[rng.rand_bounded(BASE_ELEMENTS.len() as u32) as usize].to_owned()
            } else {
                String::new()
            }
        }
    };
    let affixes_val = if let Some(d) = gd
        && !d.items_artifacts.affixes.is_empty()
    {
        let n_aff = artifact_affix_count_for_grade(d, g_idx);
        let rolled = roll_affixes_for_element_gd(d, tier_idx, &roles, &eff_elem, n_aff, rng);
        Value::Array(
            rolled
                .into_iter()
                .map(|a| {
                    let mut obj = serde_json::Map::new();
                    obj.insert("id".to_owned(), Value::String(a.id));
                    obj.insert("word".to_owned(), Value::String(a.word));
                    obj.insert("stat".to_owned(), Value::String(a.stat));
                    obj.insert("value".to_owned(), json!(a.value));
                    if !a.scope.is_empty() {
                        obj.insert(
                            "scope".to_owned(),
                            Value::Array(a.scope.into_iter().map(Value::String).collect()),
                        );
                    }
                    Value::Object(obj)
                })
                .collect(),
        )
    } else {
        Value::Array(Vec::new())
    };
    let display = spec
        .name_en
        .or(spec.name_vi)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .unwrap_or(b_name);
    let iid = ItemId::from_raw(db.alloc_id("items"))?;
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(owner.to_string()),
            kind: Some("artifact".to_owned()),
            template_id: Some(base_id.clone()),
            base: Some(base_id),
            named: spec.named.filter(|s| !s.is_empty()).map(str::to_owned),
            element: (!eff_elem.is_empty()).then_some(eff_elem),
            grade: Some(grade_rank),
            tier: Some(tier_idx as i64),
            attack: Some(b_atk * scale),
            defense: Some(b_def * scale),
            affixes: Some(affixes_val),
            name: Some(display),
            name_en: spec.name_en.map(str::to_owned),
            name_vi: spec.name_vi.map(str::to_owned),
            authored_scripted: spec.authored_scripted.then_some(true),
            qty: Some(1.0),
            value: Some(value),
            ..ItemRecord::default()
        },
    );
    Some(iid)
}

/// Grants a real `diagram_manual` item drawn from `gd.crafting_diagrams.diagrams` (never
/// minting a broken stub `"diagram"` item; `RC4A-P1-03`).
pub(crate) fn grant_diagram_manual(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    rng: &mut GodotPcg32,
    owner: PersonId,
    payload: &Value,
    realm: i64,
) -> Option<ItemId> {
    let data = gd?;
    if data.crafting_diagrams.diagrams.is_empty() {
        return None;
    }
    let explicit_id = payload
        .get("diagram_id")
        .or_else(|| payload.get("diagram"))
        .or_else(|| payload.get("item"))
        .or_else(|| payload.get("id"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty());

    let picked_def = if let Some(did) = explicit_id {
        data.crafting_diagrams.diagrams.get_by_key(did)?
    } else {
        let mut known: OrdMap<String, ()> = OrdMap::new();
        if let Some(p) = db.people.get(owner) {
            for v in &p.known_diagrams {
                if let Some(s) = v
                    .as_str()
                    .or_else(|| v.get("id").and_then(Value::as_str))
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                {
                    known.insert(s.to_owned(), ());
                }
            }
        }
        let owner_s = owner.to_string();
        for &iid in db.items_by_owner(&owner_s) {
            if let Some(it) = db.items.get(iid)
                && it.kind.as_deref() == Some("diagram_manual")
                && let Some(did) = it.diagram_id.as_deref().or(it.template_id.as_deref())
            {
                known.insert(did.to_owned(), ());
            }
        }
        let rar_off = payload
            .get("rarity_offset")
            .and_then(Value::as_i64)
            .unwrap_or(0);
        let max_realm = (realm + rar_off.max(0)).max(0) as u32;
        let max_grade = (realm + 1 + rar_off).clamp(0, 4) as u32;
        let mut cands = Vec::new();
        let mut weights = Vec::new();
        for (_, _, d) in data.crafting_diagrams.diagrams.iter() {
            if known.contains_key(&d.id) || d.realm_min > max_realm || d.grade > max_grade {
                continue;
            }
            cands.push(d);
            weights.push(1.0 + 0.4 * f64::from(d.grade));
        }
        if cands.is_empty() {
            return None;
        }
        let idx = crate::events::gates::weighted_index(&weights, f64::from(rng.randf()))?;
        cands[idx]
    };

    const DEF_DIAG_VALS: [f64; 5] = [40.0, 200.0, 1_200.0, 6_000.0, 30_000.0];
    let g_idx = (picked_def.grade as usize).min(4);
    let value = data
        .economy
        .sections
        .get("appraisal")
        .and_then(|a| a.get("diagram_manual_base_value"))
        .and_then(DataVal::as_list)
        .and_then(|l| l.get(g_idx))
        .and_then(DataVal::as_f64)
        .or_else(|| {
            crate::data_cache::story_data()
                .facts
                .diagram_manual_base_value
                .get(g_idx)
                .copied()
        })
        .or_else(|| {
            data.crafting_diagrams
                .config
                .get("diagram_manual_base_value")
                .and_then(DataVal::as_list)
                .and_then(|l| l.get(g_idx))
                .and_then(DataVal::as_f64)
        })
        .unwrap_or(DEF_DIAG_VALS[g_idx]);
    let display = if picked_def.name_vi.is_empty() {
        format!("{} manual", picked_def.name)
    } else {
        format!("{} manual ({})", picked_def.name, picked_def.name_vi)
    };
    let iid = ItemId::from_raw(db.alloc_id("items"))?;
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(owner.to_string()),
            kind: Some("diagram_manual".to_owned()),
            template_id: Some(picked_def.id.clone()),
            diagram_id: Some(picked_def.id.clone()),
            name: Some(display),
            grade: Some(i64::from(picked_def.grade)),
            qty: Some(1.0),
            value: Some(value),
            ..ItemRecord::default()
        },
    );
    Some(iid)
}

pub(crate) struct CataloguePick<'a> {
    pub(crate) kind: &'a str,
    pub(crate) max_rarity: i64,
    pub(crate) max_tier: i64,
    pub(crate) max_pill_price: f64,
    pub(crate) element: Option<&'a str>,
}

pub(crate) fn pick_catalogue_id(
    data: &GameData,
    spec: &CataloguePick<'_>,
    rng: &mut GodotPcg32,
) -> Option<String> {
    let CataloguePick {
        kind,
        max_rarity,
        max_tier,
        max_pill_price,
        element,
    } = *spec;
    let pool: Vec<String> = match kind {
        "herb" => {
            let filtered: Vec<String> = data
                .items_herbs
                .herbs
                .iter()
                .filter(|(_, _, h)| {
                    i64::from(h.rarity) <= max_rarity.max(1)
                        && element
                            .is_none_or(|el| h.element == el || h.elements.iter().any(|e| e == el))
                })
                .map(|(_, k, _)| k.to_owned())
                .collect();
            if filtered.is_empty() && element.is_some() {
                data.items_herbs
                    .herbs
                    .iter()
                    .filter(|(_, _, h)| i64::from(h.rarity) <= max_rarity.max(1))
                    .map(|(_, k, _)| k.to_owned())
                    .collect()
            } else {
                filtered
            }
        }
        "material" => {
            let filtered: Vec<String> = data
                .items_materials
                .iter()
                .filter(|(_, _, m)| {
                    i64::from(m.rarity) <= max_rarity.max(1)
                        && element.is_none_or(|el| m.element == el)
                })
                .map(|(_, k, _)| k.to_owned())
                .collect();
            if filtered.is_empty() && element.is_some() {
                data.items_materials
                    .iter()
                    .filter(|(_, _, m)| i64::from(m.rarity) <= max_rarity.max(1))
                    .map(|(_, k, _)| k.to_owned())
                    .collect()
            } else {
                filtered
            }
        }
        "pill" => data
            .items_recipes
            .recipes
            .iter()
            .filter(|(_, _, r)| {
                r.price <= max_pill_price
                    && r.effect.get("type").and_then(DataVal::as_str) != Some("breakthrough")
            })
            .map(|(_, k, _)| k.to_owned())
            .collect(),
        "artifact" => data
            .items_artifacts
            .bases
            .iter()
            .filter_map(|b| b.get("id").and_then(DataVal::as_str).map(str::to_owned))
            .collect(),
        "cong_phap" => data
            .items_cong_phap
            .templates
            .iter()
            .filter(|(_, _, t)| i64::from(t.tier) <= max_tier.max(1))
            .map(|(_, k, _)| k.to_owned())
            .collect(),
        "talisman" => {
            let mut pool = Vec::new();
            let mut fallback = Vec::new();
            let rar_cap = max_rarity.max(1);
            for (_, k, t) in data.crafting_talismans.talismans.iter() {
                if k == "pha_canh" || t.category == "breakthrough" {
                    continue;
                }
                let min_t = t
                    .fields
                    .get("min_tier")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(0);
                if min_t > max_tier {
                    continue;
                }
                fallback.push(k.to_owned());
                let is_fixed = t.fields.get("tier_mode").and_then(DataVal::as_str) == Some("fixed");
                let eff_rar = t
                    .fields
                    .get("rarity")
                    .and_then(DataVal::as_i64)
                    .unwrap_or_else(|| {
                        if is_fixed {
                            t.fields
                                .get("fixed_tier")
                                .and_then(DataVal::as_i64)
                                .map_or(1, |ft| (ft + 1).max(1))
                        } else {
                            1
                        }
                    });
                if eff_rar <= rar_cap {
                    pool.push(k.to_owned());
                }
            }
            if pool.is_empty() { fallback } else { pool }
        }
        "treasure" => data
            .items_treasures
            .iter()
            .filter(|(_, _, t)| i64::from(t.rarity) <= max_rarity.max(1))
            .map(|(_, k, _)| k.to_owned())
            .collect(),
        "diagram_manual" => data
            .crafting_diagrams
            .diagrams
            .iter()
            .map(|(_, k, _)| k.to_owned())
            .collect(),
        "beast_egg" => collect_catalogue_entries(
            data.creatures_linh_thu.config.get("beast_families"),
            "rarity",
            max_rarity.max(1),
        ),
        "insect_brood" => {
            if max_tier < 0 {
                Vec::new()
            } else {
                collect_catalogue_entries(
                    data.creatures_linh_trung.config.get("species"),
                    "tier",
                    max_tier,
                )
            }
        }
        _ => Vec::new(),
    };
    (!pool.is_empty()).then(|| pool[rng.rand_bounded(pool.len() as u32) as usize].clone())
}

pub(super) fn collect_catalogue_entries(
    raw: Option<&DataVal>,
    filter_key: &str,
    max_v: i64,
) -> Vec<String> {
    let ok = |v: &DataVal| {
        v.get(filter_key)
            .and_then(DataVal::as_i64)
            .is_none_or(|x| x <= max_v)
    };
    match raw {
        Some(DataVal::List(l)) => l
            .iter()
            .filter(|v| ok(v))
            .filter_map(|v| v.get("id").and_then(DataVal::as_str).map(str::to_owned))
            .collect(),
        Some(DataVal::Map(m)) => m
            .iter()
            .filter(|(_, v)| ok(v))
            .map(|(k, v)| {
                v.get("id")
                    .and_then(DataVal::as_str)
                    .map_or_else(|| k.clone(), str::to_owned)
            })
            .collect(),
        _ => Vec::new(),
    }
}

pub(crate) fn resolve_item_meta(
    data: Option<&GameData>,
    kind: &str,
    template_id: &str,
    realm: i64,
) -> (String, f64) {
    if let Some(d) = data {
        if let Some(it) = d.combat_items.get_by_key(template_id) {
            return (it.name.clone(), 120.0 * (1.0 + realm as f64));
        }
        if let Some(n) = d.named_items.get_by_key(template_id) {
            return (n.name.clone(), 600.0 * (1.0 + realm as f64));
        }
        if let Some(t) = d.items_treasures.get_by_key(template_id) {
            return (t.name.clone(), t.base_value.max(400.0));
        }
        if let Some(h) = d.items_herbs.herbs.get_by_key(template_id) {
            return (h.name.clone(), 60.0 * (1.0 + realm as f64));
        }
        if let Some(m) = d.items_materials.get_by_key(template_id) {
            return (m.name.clone(), 50.0 * (1.0 + realm as f64));
        }
        if let Some(r) = d.items_recipes.recipes.get_by_key(template_id) {
            return (r.name.clone(), r.price.max(80.0));
        }
        if let Some(c) = d.items_cong_phap.templates.get_by_key(template_id) {
            return (c.name.clone(), 200.0 * (1.0 + realm as f64));
        }
        if let Some(tl) = d.crafting_talismans.talismans.get_by_key(template_id) {
            return (tl.name.clone(), 120.0 * (1.0 + realm as f64));
        }
        if let Some(b) = find_artifact_base(d, template_id)
            && let Some(nm) = b.get("name").and_then(DataVal::as_str)
        {
            return (nm.to_owned(), 180.0 * (1.0 + realm as f64));
        }
    }
    (
        format!("{kind}:{template_id}"),
        50.0 * (1.0 + realm.max(0) as f64),
    )
}
