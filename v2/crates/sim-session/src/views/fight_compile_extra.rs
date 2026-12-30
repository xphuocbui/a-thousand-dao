//! Shared combat/formation/technique helpers for `fight_compile.rs`, `fight.rs`, `character.rs`,
//! and `dao.rs` — keeps every module `<= 780` LOC and guarantees single-source parity with v1.

use serde_json::{Value, json};
use sim_combat::compiler::constants::data_val_to_json;
use sim_core::{OrdMap, gmath};
use sim_data::records_entities::PersonDiagramRecord;
use sim_data::{CongPhapTemplateDef, DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::linh_can::LinhCan;
use sim_rules::character::stat_sheet::StatSheet;
use sim_rules::cultivation::cong_phap;
use sim_rules::dao::way::{DaoWayCatalog, WayCharState};
use sim_rules::dao::{capability_param_f64, person_capabilities};
use sim_state::{Holder, WorldDb};

use super::fight_companions::slotted_tech_keys_with_gd;
use super::fight_compile_slots::{ArtPushCtx, FreeSlotTracker, push_lib_art_with_free};
use crate::views::len_u32;

const COMBAT_ELEMENTS: &[&str] = &[
    "metal", "wood", "water", "fire", "earth", "ice", "thunder", "wind", "light", "dark",
];

/// Returns `true` when `el` is a recognized `sim-combat` element token.
#[must_use]
pub(crate) fn is_combat_element(el: &str) -> bool {
    COMBAT_ELEMENTS.contains(&el)
}

/// Extracts element/variant slugs from a [`CongPhapTemplateDef::names`] field.
#[must_use]
pub(crate) fn tpl_elements(tpl: &CongPhapTemplateDef) -> Vec<String> {
    tpl.names
        .as_list()
        .map(|list| {
            list.iter()
                .filter_map(DataVal::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}

/// Extracts `(ability_id, unlock_layer)` pairs from a [`CongPhapTemplateDef`].
#[must_use]
pub(crate) fn tpl_abilities(tpl: &CongPhapTemplateDef) -> Vec<(String, f64)> {
    tpl.abilities
        .iter()
        .filter_map(|ab| {
            let aid = ab.get("ability_id").and_then(DataVal::as_str)?;
            let ul = ab
                .get("unlock_layer")
                .and_then(DataVal::as_f64)
                .unwrap_or(1.0);
            Some((aid.to_owned(), ul))
        })
        .collect()
}

/// Converts [`CongPhapTemplateDef::passives`] into JSON modifier objects.
#[must_use]
pub(crate) fn tpl_passives_json(tpl: &CongPhapTemplateDef) -> Vec<Value> {
    tpl.passives.iter().map(data_val_to_json).collect()
}

/// Extracts `(effect_name, unlock_layer)` pairs from a [`CongPhapTemplateDef`].
#[must_use]
pub(crate) fn tpl_effects(tpl: &CongPhapTemplateDef) -> Vec<(String, i64)> {
    tpl.effects
        .iter()
        .filter_map(|ef| match ef {
            DataVal::Str(s) if !s.is_empty() => Some((s.clone(), 1)),
            _ => {
                let name = ef
                    .get("name")
                    .and_then(DataVal::as_str)
                    .filter(|s| !s.is_empty())?;
                let ul = ef
                    .get("unlock_layer")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(1);
                Some((name.to_owned(), ul))
            }
        })
        .collect()
}

/// Resolves a character's technique `tech_id` fallback against `gd.items_cong_phap.templates`.
#[must_use]
pub(crate) fn resolve_tech_template<'a>(
    gd: &'a GameData,
    key: &str,
    entry: &sim_data::records_entities::PersonTechRecord,
) -> Option<&'a CongPhapTemplateDef> {
    let id_hint = entry
        .def
        .as_deref()
        .map(|d| d.tech_id.as_str())
        .or(entry.id.as_deref())
        .filter(|s| !s.is_empty())
        .unwrap_or(key);
    gd.items_cong_phap
        .templates
        .get_by_key(id_hint)
        .or_else(|| gd.items_cong_phap.templates.get_by_key(key))
}

/// Compiles slotted usable techniques (including `entry.def == None` fallback to `items_cong_phap`).
pub(super) struct TechCompileOut<'a> {
    pub art_cap: usize,
    pub art_seen: &'a mut Vec<String>,
    pub arts: &'a mut Vec<Value>,
    pub modifiers: &'a mut Vec<Value>,
    pub tech_layers: &'a mut serde_json::Map<String, Value>,
    pub tech_effects: &'a mut Vec<Value>,
    pub free_tracker: &'a mut FreeSlotTracker,
}

/// Resolves a [`cong_phap::TechniqueEntryView`] using `entry.def` or `gd.items_cong_phap.templates`,
/// preserving `entry.adapted_copy` even when `entry.id` differs from the map key (`RC5C-P1-03`).
pub(crate) fn resolve_tech_entry_with_gd(
    person: &PersonRecord,
    key: &str,
    gd: &GameData,
) -> Option<cong_phap::TechniqueEntryView> {
    if let Some(tv) = cong_phap::technique_entry_with_gd(person, key, gd) {
        return Some(tv);
    }
    let entry = person.techniques.get(key)?;
    let tpl = resolve_tech_template(gd, key, entry)?;
    let layer = entry.layer.or(entry.level).unwrap_or(1).max(1);
    let layers = match &tpl.layers {
        DataVal::List(list) => (list.len() as i64).max(1),
        other => other.as_i64().unwrap_or(1).max(1),
    };
    Some(cong_phap::TechniqueEntryView {
        key: key.to_owned(),
        name: if tpl.name.is_empty() {
            key.to_owned()
        } else {
            tpl.name.clone()
        },
        tech_kind: if tpl.tech_kind.is_empty() {
            "main".to_owned()
        } else {
            tpl.tech_kind.clone()
        },
        tier: tpl.tier as usize,
        layer,
        layers,
        names: tpl_elements(tpl),
        adapted_copy: entry.adapted_copy.unwrap_or(false),
        bonuses: Vec::new(),
    })
}

pub(super) fn compile_slotted_techniques(
    person: &PersonRecord,
    gd: &GameData,
    lc: &LinhCan,
    out: &mut TechCompileOut<'_>,
) {
    for key in slotted_tech_keys_with_gd(person, gd, lc) {
        let Some(entry) = person.techniques.get(&key) else {
            continue;
        };
        let tview = resolve_tech_entry_with_gd(person, &key, gd);
        if let Some(ref tv) = tview
            && !cong_phap::usable(lc, tv)
        {
            continue;
        }
        let is_adapted = tview
            .as_ref()
            .is_some_and(|tv| cong_phap::is_adapted_bypass(lc, tv));
        let layer = entry.layer.unwrap_or(entry.level.unwrap_or(1)).max(1);
        let tpl_opt = entry
            .def
            .is_none()
            .then(|| resolve_tech_template(gd, &key, entry))
            .flatten();
        let tid = entry
            .def
            .as_deref()
            .map(|d| d.tech_id.clone())
            .or_else(|| tpl_opt.map(|t| t.id.clone()))
            .unwrap_or_else(|| key.clone());
        out.tech_layers.insert(tid.clone(), json!(layer));
        let extra = is_adapted.then(|| json!({"adapted_copy": true}));
        let prev_eff_len = out.tech_effects.len();
        if let Some(def) = &entry.def {
            if !def.effects.is_empty() {
                for ef in &def.effects {
                    let ul = ef.get("unlock_layer").and_then(Value::as_i64).unwrap_or(1);
                    if layer >= ul
                        && let Some(nm) = ef
                            .get("name")
                            .and_then(Value::as_str)
                            .or_else(|| ef.as_str())
                        && !out.tech_effects.iter().any(|x| x.as_str() == Some(nm))
                    {
                        out.tech_effects.push(Value::String(nm.to_owned()));
                    }
                }
            } else {
                push_lib_tech_effects(gd, &tid, layer, out.tech_effects);
            }
            for ef in &out.tech_effects[prev_eff_len..] {
                if let Some(nm) = ef.as_str() {
                    out.free_tracker.absorb_effect(gd, nm);
                }
            }
            for ab in &def.abilities {
                if (layer as f64) >= ab.unlock_layer {
                    push_lib_art_with_free(
                        &mut ArtPushCtx {
                            gd,
                            cap: out.art_cap,
                            seen: out.art_seen,
                            arts: out.arts,
                            free_tracker: Some(out.free_tracker),
                        },
                        &ab.ability_id,
                        false,
                        false,
                        extra.clone(),
                    );
                }
            }
            if let Some(passives) = &def.passives {
                for pl in passives {
                    let mut p = pl.clone();
                    if is_adapted && let Some(v) = p.get("value").and_then(Value::as_f64) {
                        p["value"] = json!(v * 0.90);
                    }
                    out.modifiers.push(p);
                }
            }
        } else if let Some(tpl) = tpl_opt {
            let tpl_effs = tpl_effects(tpl);
            if !tpl_effs.is_empty() {
                for (nm, ul) in tpl_effs {
                    if layer >= ul
                        && !out
                            .tech_effects
                            .iter()
                            .any(|x| x.as_str() == Some(nm.as_str()))
                    {
                        out.tech_effects.push(Value::String(nm));
                    }
                }
            } else {
                push_lib_tech_effects(gd, &tid, layer, out.tech_effects);
            }
            for ef in &out.tech_effects[prev_eff_len..] {
                if let Some(nm) = ef.as_str() {
                    out.free_tracker.absorb_effect(gd, nm);
                }
            }
            for (aid, ul) in tpl_abilities(tpl) {
                if (layer as f64) >= ul {
                    push_lib_art_with_free(
                        &mut ArtPushCtx {
                            gd,
                            cap: out.art_cap,
                            seen: out.art_seen,
                            arts: out.arts,
                            free_tracker: Some(out.free_tracker),
                        },
                        &aid,
                        false,
                        false,
                        extra.clone(),
                    );
                }
            }
            for mut p in tpl_passives_json(tpl) {
                if is_adapted && let Some(v) = p.get("value").and_then(Value::as_f64) {
                    p["value"] = json!(v * 0.90);
                }
                out.modifiers.push(p);
            }
        }
    }
}

fn push_lib_tech_effects(gd: &GameData, tid: &str, layer: i64, dst: &mut Vec<Value>) {
    if let Some(lib_te) = gd.combat_library_meta.tech_effects.get(tid) {
        for ef in lib_te {
            if layer >= i64::from(ef.unlock_layer)
                && !dst.iter().any(|x| x.as_str() == Some(ef.name.as_str()))
            {
                dst.push(Value::String(ef.name.clone()));
            }
        }
    }
}

/// Resolves a diagram node/slot definition slice (`nodes` first, then `slots`).
#[must_use]
pub(crate) fn diagram_node_list(def: &sim_data::DiagramDef) -> Option<&[DataVal]> {
    def.fields
        .get("nodes")
        .or_else(|| def.fields.get("slots"))
        .and_then(DataVal::as_list)
}

/// Checks whether a diagram node/link `DataVal` is open at effective level `level`.
#[must_use]
pub(crate) fn diagram_entry_open(entry: &DataVal, level: i64) -> bool {
    entry.get("unlock").and_then(DataVal::as_i64).unwrap_or(1) <= level
}

/// Returns the effective level of a diagram matching v1 `Diagrams.level_eff` (`diagrams.gd:46-48`).
#[must_use]
pub(crate) fn diagram_level_eff(
    gd: &GameData,
    person: &PersonRecord,
    raw_level: i64,
    diag_def: &sim_data::DiagramDef,
) -> i64 {
    let own_max = diag_def
        .fields
        .get("max_level")
        .and_then(DataVal::as_i64)
        .unwrap_or(99)
        .max(1);
    let global_max = gd
        .crafting_diagrams
        .config
        .get("strength")
        .and_then(|s| s.get("max_level"))
        .and_then(DataVal::as_i64)
        .unwrap_or(5)
        .max(1);
    let skill_lv = person
        .skills
        .as_ref()
        .and_then(|m| m.get("tran_phap"))
        .map_or(0, |s| s.level.max(0));
    let cap_bonus = if person_capabilities(person).contains(&15) {
        capability_param_f64(gd, 15, "extra_levels", 2.0) as i64
    } else {
        0
    };
    let cap = global_max.min(skill_lv + 1) + cap_bonus;
    raw_level.min(cap).min(own_max).max(1)
}

/// Returns diagram strength `S` matching v1 Formula F1 (`diagrams.gd:173-186`).
#[must_use]
pub(crate) fn diagram_strength(gd: &GameData, grade: u32, level: i64, power_pct: f64) -> f64 {
    let st = gd.crafting_diagrams.config.get("strength");
    let mults: Vec<f64> = st
        .and_then(|s| s.get("grade_mult"))
        .and_then(DataVal::as_list)
        .map(|l| l.iter().filter_map(DataVal::as_f64).collect())
        .filter(|v: &Vec<f64>| !v.is_empty())
        .unwrap_or_else(|| vec![1.0, 1.15, 1.3, 1.5, 1.75]);
    let growth = st
        .and_then(|s| s.get("level_growth"))
        .and_then(DataVal::as_f64)
        .unwrap_or(1.25);
    let s_min = st
        .and_then(|s| s.get("s_min"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25);
    let s_max = st
        .and_then(|s| s.get("s_max"))
        .and_then(DataVal::as_f64)
        .unwrap_or(8.0);
    let g_idx = (grade as usize).min(mults.len().saturating_sub(1));
    let val =
        mults[g_idx] * gmath::pow(growth, (level - 1).max(0) as f64) * (1.0 + power_pct / 100.0);
    gmath::clamp_f64(val, s_min, s_max)
}

/// Returns diagram share matching v1 `Diagrams.share_of` (`diagrams.gd:197-201`, `RC505-P1-30`).
#[must_use]
pub(crate) fn diagram_share(gd: &GameData, laid: bool, is_blind: bool) -> f64 {
    let sh = gd.crafting_diagrams.config.get("share");
    if laid {
        sh.and_then(|s| s.get("laid"))
            .and_then(DataVal::as_f64)
            .unwrap_or(1.0)
    } else if is_blind {
        sh.and_then(|s| s.get("blind"))
            .and_then(DataVal::as_f64)
            .unwrap_or(0.5)
    } else {
        sh.and_then(|s| s.get("carried"))
            .and_then(DataVal::as_f64)
            .unwrap_or(0.7)
    }
}

/// Formula F2: `ceil(N * fuel_frac[g] * fuel_growth^(L-1) * linh_thach_max[realm] - 1e-6)`.
#[must_use]
pub(crate) fn diagram_fuel_cost(
    gd: &GameData,
    open_nodes: usize,
    grade: u32,
    level: i64,
    realm_index: i64,
) -> f64 {
    let fu = gd.crafting_diagrams.config.get("fuel");
    let fracs: Vec<f64> = fu
        .and_then(|f| f.get("fuel_frac"))
        .and_then(DataVal::as_list)
        .map(|l| l.iter().filter_map(DataVal::as_f64).collect())
        .filter(|v: &Vec<f64>| !v.is_empty())
        .unwrap_or_else(|| vec![0.002, 0.003, 0.0045, 0.007, 0.01]);
    let growth = fu
        .and_then(|f| f.get("fuel_growth"))
        .and_then(DataVal::as_f64)
        .unwrap_or(1.35);
    let r_idx = realm_index.clamp(0, gd.realms.len().saturating_sub(1) as i64) as usize;
    let realm_slug = gd
        .realms
        .iter()
        .nth(r_idx)
        .map(|(_, slug, _)| slug.to_owned());
    let budget = realm_slug
        .as_ref()
        .and_then(|slug| gd.events_budgets.per_realm.get(slug))
        .and_then(|m| m.get("linh_thach_max"))
        .and_then(DataVal::as_f64)
        .unwrap_or_else(|| 80.0 * gmath::pow(6.0, r_idx as f64));
    let g_idx = (grade as usize).min(fracs.len().saturating_sub(1));
    let raw =
        (open_nodes as f64) * fracs[g_idx] * gmath::pow(growth, (level - 1).max(0) as f64) * budget;
    (gmath::ceili(raw - 1e-6).max(0)) as f64
}

/// Formula F6: `reserve_share * (1 - min(reserve_eff_pct, 50) / 100)`.
#[must_use]
pub(crate) fn diagram_reserve_share(diag_def: &sim_data::DiagramDef, reserve_eff_pct: f64) -> f64 {
    let base = diag_def
        .fields
        .get("reserve_share")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.0);
    (base * (1.0 - reserve_eff_pct.clamp(0.0, 50.0) / 100.0)).max(0.0)
}

/// Resolves the canonical diagram ID from a [`PersonDiagramRecord`] (`diagram_id` first, then `id`).
#[must_use]
pub(crate) fn resolve_diagram_id(diag: &PersonDiagramRecord) -> Option<&str> {
    diag.diagram_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| (!diag.id.is_empty()).then_some(diag.id.as_str()))
}

/// Resolves the starter diagram ID from `crafting_diagrams.json` (fallback `"truong_xa"`).
#[must_use]
pub(crate) fn starter_diagram_id(gd: &GameData) -> &str {
    gd.crafting_diagrams
        .config
        .get("starter")
        .and_then(DataVal::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or("truong_xa")
}

/// Builds a `known_diagrams` lookup supporting both string IDs and `{id, level}` object records.
#[must_use]
pub(crate) fn parse_known_diagrams(person: &PersonRecord) -> OrdMap<String, i64> {
    let mut out = OrdMap::new();
    for v in &person.known_diagrams {
        if let Some(s) = v.as_str().filter(|s| !s.is_empty()) {
            out.insert(s.to_owned(), 1);
        } else if let Some(obj) = v.as_object()
            && let Some(id) = obj
                .get("id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
        {
            let lv = obj.get("level").and_then(Value::as_i64).unwrap_or(1).max(1);
            out.insert(id.to_owned(), lv);
        }
    }
    out
}

/// Bundled context for [`build_diagram_panel_payload`] (`RC14-5C-07`, `RC14-5C-12`, `RC14-5C-30`).
pub(crate) struct DiagramPayloadCtx<'a> {
    pub person: &'a PersonRecord,
    pub db: &'a WorldDb,
    pub gd: &'a GameData,
    pub sheet: &'a StatSheet,
    pub slots_cap: usize,
    pub has_diagram_always_effect: bool,
    pub situation: &'a str,
    pub for_ranking: bool,
    /// Pure arena: the diagram is carried but never laid (`game_session.gd:12750-12790`).
    pub pure_arena: bool,
    /// Structured Way `closes.life_rules.no_ground_formations`: carried only, never laid (`RC-W6AR1-02`).
    pub no_ground_formations: bool,
    /// Carried formation share from `life.carried_ground_share` (`A Formation within the Body`, `The Sky Is Your Array`).
    pub carried_ground_share: Option<f64>,
}

/// Emits the exact `panel_payload` JSON schema required by `sim-combat/src/compiler/build_diagram.rs:19-46`.
#[must_use]
pub(crate) fn build_diagram_panel_payload(ctx: DiagramPayloadCtx<'_>) -> Option<Value> {
    let DiagramPayloadCtx {
        person,
        db,
        gd,
        sheet,
        slots_cap,
        has_diagram_always_effect,
        situation,
        for_ranking,
        pure_arena,
        no_ground_formations,
        carried_ground_share,
    } = ctx;
    let is_blind = situation == "blind";
    let is_foreseen = situation == "foreseen";
    let diagram_always = has_diagram_always_effect
        || person
            .extras
            .get("diagram_always")
            .and_then(Value::as_bool)
            .unwrap_or(false);
    let diag = if person.is_player {
        // RC15-5C-11: ambush + `diagram_always` lays the FORESEEN preset; plain ambush without an
        // ambush preset fights with no diagram (`diagrams.gd:856-898`).
        let ambush_strict = situation == "ambush" && !diagram_always;
        let use_foreseen = is_foreseen || (situation == "ambush" && diagram_always);
        let primary = if use_foreseen {
            person.diagram_preset_foreseen.as_ref()
        } else {
            person.diagram_preset_ambush.as_ref()
        };
        let secondary = if ambush_strict {
            None
        } else if use_foreseen {
            person.diagram_preset_ambush.as_ref()
        } else {
            person.diagram_preset_foreseen.as_ref()
        };
        let fallback = if ambush_strict {
            None
        } else {
            person.diagram.as_ref()
        };
        primary
            .filter(|d| resolve_diagram_id(d).is_some())
            .or_else(|| secondary.filter(|d| resolve_diagram_id(d).is_some()))
            .or(fallback)
    } else {
        person
            .diagram
            .as_ref()
            .filter(|d| resolve_diagram_id(d).is_some())
            .or(person.diagram_preset_foreseen.as_ref())
            .or(person.diagram_preset_ambush.as_ref())
    }?;
    let did = resolve_diagram_id(diag)?;
    let def = gd.crafting_diagrams.diagrams.get_by_key(did)?;
    // Gate `known_diagrams` strictly for the player; NPCs use their authored/generated diagram (`RC05-P1-43`).
    if person.is_player {
        let known = parse_known_diagrams(person);
        if !known.contains_key(did) && did != starter_diagram_id(gd) {
            return None;
        }
    }
    let level_eff = diagram_level_eff(gd, person, diag.level.max(1), def);
    let mut rec_map = serde_json::Map::new();
    for (k, v) in def.fields.iter() {
        rec_map.insert(k.clone(), data_val_to_json(v));
    }
    rec_map.insert("id".to_owned(), json!(def.id));
    rec_map.insert("grade".to_owned(), json!(def.grade));
    // When `!diag.slots.is_empty()`, treat `diag.slots` as authoritative with zero fallback to `diag.placement` (`RC14-5C-30`).
    let placement: Vec<String> = if !diag.slots.is_empty() {
        diag.slots
            .iter()
            .map(|s| s.art_id.clone().unwrap_or_default())
            .collect()
    } else {
        diag.placement.clone()
    };
    // Require `for_ranking || purse >= need` to lay a formation (`RC14-5C-07`, `diagrams.gd:1203-1226`).
    let open_n = diagram_open_node_count(def, level_eff);
    let need = diagram_fuel_cost(gd, open_n, def.grade, level_eff, person.realm_index);
    let purse = if person.is_player {
        db.ledger.balance(&Holder::Player)
    } else if let Some(pid) = person.parsed_id() {
        db.ledger.balance(&Holder::Npc(pid))
    } else {
        0.0
    };
    let affordable = for_ranking || purse + 1e-9 >= need;
    // Honor explicit `diag.lay == false` even when `diagram_always` is set (`diagrams.gd:197-201`).
    let laid = !pure_arena
        && !no_ground_formations
        && diag.lay
        && (diagram_always || is_foreseen)
        && affordable;
    let s_val = diagram_strength(gd, def.grade, level_eff, sheet.total("formation_power_pct"));
    let share = if !laid {
        carried_ground_share.unwrap_or_else(|| diagram_share(gd, false, is_blind))
    } else {
        diagram_share(gd, true, is_blind)
    };
    Some(json!({
        "record": Value::Object(rec_map),
        "placement": placement,
        "level": level_eff,
        "slots": slots_cap as i64,
        "s": s_val,
        "share": share,
        "laid": laid,
        "eff": sheet.total("reserve_eff_pct"),
    }))
}

/// Collects combat art IDs legitimately owned by `person` (slotted usable Cong Phap,
/// controlled equipped items, and open Dao Way nodes).
#[must_use]
pub(crate) fn collect_character_art_pool_ids(
    person: &PersonRecord,
    owned_items: &[ItemRecord],
    used_ids: &[String],
    gd: &GameData,
    way_catalog: Option<&DaoWayCatalog>,
    way_state: Option<&WayCharState>,
) -> Vec<String> {
    let lc = LinhCan::from_person(person);
    let mut out = Vec::new();
    let push = |dst: &mut Vec<String>, aid: &str| {
        if !aid.is_empty()
            && gd.combat_arts.get_by_key(aid).is_some()
            && !dst.iter().any(|x| x == aid)
        {
            dst.push(aid.to_owned());
        }
    };
    for key in slotted_tech_keys_with_gd(person, gd, &lc) {
        let Some(entry) = person.techniques.get(&key) else {
            continue;
        };
        let layer = entry.layer.unwrap_or(entry.level.unwrap_or(1)).max(1) as f64;
        if let Some(tview) = resolve_tech_entry_with_gd(person, &key, gd)
            && !cong_phap::usable(&lc, &tview)
        {
            continue;
        }
        if let Some(def) = entry.def.as_deref() {
            for ab in &def.abilities {
                if layer >= ab.unlock_layer {
                    push(&mut out, &ab.ability_id);
                }
            }
        } else if let Some(tpl) = resolve_tech_template(gd, &key, entry) {
            for (aid, ul) in tpl_abilities(tpl) {
                if layer >= ul {
                    push(&mut out, &aid);
                }
            }
        }
    }
    for iid in used_ids {
        let Some(it) = owned_items.iter().find(|x| &x.id == iid) else {
            continue;
        };
        if !crate::views::is_item_not_lost_or_destroyed(it)
            || it.reserved.unwrap_or(false)
            || it.consigned.unwrap_or(false)
        {
            continue;
        }
        if let Some(named) = it.named.as_deref().filter(|s| !s.is_empty())
            && let Some(cit) = gd.combat_items.get_by_key(named)
        {
            for av in &cit.arts {
                if let Some(aid) = av.as_str() {
                    push(&mut out, aid);
                }
            }
        }
        if let Some(arr) = it.arts.as_ref().and_then(Value::as_array) {
            for av in arr {
                if let Some(aid) = av.as_str() {
                    push(&mut out, aid);
                }
            }
        }
        if let Some(bd) = gd.combat_bases.get_by_key(it.base.as_deref().unwrap_or(""))
            && bd.roles.iter().any(|rl| rl == "weapon")
            && let Some(ca) = bd.common_art.as_deref()
        {
            push(&mut out, ca);
        }
    }
    if let (Some(wc), Some(ws)) = (way_catalog, way_state) {
        let mut wids: Vec<&String> = ws.way_nodes_open.keys().collect();
        wids.sort();
        for wid in wids {
            let Some(wg) = wc.way(wid) else { continue };
            let mut open = ws.way_nodes_open.get(wid).cloned().unwrap_or_default();
            open.sort();
            for nid in open {
                if let Some(aid) = wg.nodes.get(nid as usize).and_then(|n| n.art_id.as_deref()) {
                    push(&mut out, aid);
                }
            }
        }
    }
    out
}

/// Returns the number of open nodes at `level` inside `diag_def`.
#[must_use]
pub(crate) fn diagram_open_node_count(diag_def: &sim_data::DiagramDef, level: i64) -> usize {
    diagram_node_list(diag_def).map_or(0, |list| {
        list.iter().filter(|n| diagram_entry_open(n, level)).count()
    })
}

/// Converts a diagram slot count for DTO exposure safely.
#[must_use]
pub(crate) fn diagram_slot_count_u32(diag_def: &sim_data::DiagramDef) -> u32 {
    diagram_node_list(diag_def).map_or(3, |l| len_u32(l.len()))
}

/// Resolves effective combat talisman tier per oracle `talismans.gd:2734-2742` (`RC16-5C-05`):
/// `tier_mode == "fixed"` keeps its `fixed_tier` even above `realm_index` (e.g., `than_hanh`),
/// while scaled talismans exceeding `realm_index` are rejected (`None`), never clamped down.
pub(super) fn resolve_combat_talisman_tier(
    tdef: &sim_data::TalismanDef,
    raw_tier: i64,
    realm_idx: i64,
    max_r: i64,
) -> Option<i64> {
    if tdef.fields.get("tier_mode").and_then(DataVal::as_str) == Some("fixed") {
        let fixed = tdef
            .fields
            .get("fixed_tier")
            .and_then(DataVal::as_i64)
            .unwrap_or(raw_tier);
        Some(fixed.clamp(0, max_r))
    } else if raw_tier > realm_idx {
        None
    } else {
        Some(raw_tier.clamp(0, max_r))
    }
}

pub(super) fn is_usable_talisman(x: &ItemRecord) -> bool {
    x.kind.as_deref().is_none_or(|k| k == "talisman")
        && x.is_phu_bao != Some(true)
        && !x.reserved.unwrap_or(false)
        && !x.consigned.unwrap_or(false)
        && crate::views::is_item_not_lost_or_destroyed(x)
        && x.qty.unwrap_or(0.0) > 0.0
}

pub(super) fn sum_talisman_stack_qty(
    owned_items: &[ItemRecord],
    tpl: &str,
    tier: i64,
    max_r: i64,
) -> i64 {
    owned_items
        .iter()
        .filter(|x| {
            is_usable_talisman(x)
                && crate::views::item_template_id(x) == Some(tpl)
                && x.tier.or(x.grade).unwrap_or(0).clamp(0, max_r) == tier
        })
        .map(|x| sim_core::gmath::floori(x.qty.unwrap_or(0.0)).max(0))
        .sum()
}
