//! Mutation executors for `world_scripted_events.json` (`256` events).
//!
//! Converts `sim_data::ScriptedEventDef` into runtime [`ScriptedEventDef`] and applies
//! defensive upgrade-only mutations to living cast members, sects, places, regions, and markets
//! without bypassing `MoneyLedger` or breaking `WorldDb::audit()`.

use serde_json::{Value, json};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, SectId};
use sim_data::records_entities::{CopingTraitRecord, PersonTechRecord};
use sim_data::{DataVal, GameData, ItemRecord, ScriptedEventDef as DataScripted};
use sim_state::WorldDb;

use crate::data_cache::{enqueue_story_tie_op, realm_slug_to_index};
use crate::events::convert::dataval_to_json;
use crate::scripted::extra_mutations::{
    apply_market_shocks, apply_region_qi_shift, apply_rich_world_mutations, apply_sect_war_end,
    apply_sect_war_start, apply_vassal_loyalty,
};
use crate::scripted::{ScriptedBranch, ScriptedEventDef};

/// Converts all `256` authored `world_scripted_events.json` entries from [`GameData`].
#[must_use]
pub fn convert_scripted_events(gd: &GameData) -> Vec<ScriptedEventDef> {
    gd.scripted_events
        .iter()
        .map(|(_, _, e)| convert_one(e))
        .collect()
}

fn convert_one(e: &DataScripted) -> ScriptedEventDef {
    let required_cast = if !e.requires_alive.is_empty() {
        e.requires_alive.clone()
    } else if !e.cast_key.is_empty() {
        vec![e.cast_key.clone()]
    } else {
        Vec::new()
    };
    let branches = e
        .branches
        .iter()
        .map(|b| {
            let mut mutations_json = OrdMap::new();
            for (k, v) in b.mutations.iter() {
                mutations_json.insert(k.clone(), dataval_to_json(v));
            }
            let set_world_flags = b
                .mutations
                .get("set_world_flags")
                .and_then(DataVal::as_list)
                .map(|list| {
                    list.iter()
                        .filter_map(DataVal::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            let text_en = if !b.headline_en.is_empty() {
                b.headline_en.clone()
            } else {
                e.legacy_title_en.clone()
            };
            let text_vi = if !b.headline_vi.is_empty() {
                b.headline_vi.clone()
            } else {
                e.legacy_title_vi.clone()
            };
            ScriptedBranch {
                branch_id: if b.branch_id.is_empty() {
                    "default".to_owned()
                } else {
                    b.branch_id.clone()
                },
                required_world_flag: b.requires_flags.first().cloned(),
                forbidden_world_flag: b.forbidden_flags.first().cloned(),
                text: if !text_en.is_empty() {
                    text_en.clone()
                } else {
                    text_vi.clone()
                },
                text_vi,
                text_en,
                required_flags_all: b.requires_flags.clone(),
                forbidden_flags_all: b.forbidden_flags.clone(),
                sect_id: (!e.sect.is_empty()).then(|| e.sect.clone()),
                sect_treasury_delta: 0.0,
                sect_loyalty_delta: 0.0,
                set_world_flags,
                mutations: mutations_json,
            }
        })
        .collect();
    ScriptedEventDef {
        id: e.id.clone(),
        year: e.year,
        season: e.season,
        required_cast,
        branches,
    }
}

/// Applies all authored mutations inside a fired scripted event branch.
pub(super) struct ScriptedMutCtx<'a> {
    pub(super) actors: &'a [PersonId],
    pub(super) sect_key: Option<&'a str>,
    pub(super) ev_id: &'a str,
    pub(super) year: i32,
    pub(super) season: u32,
    pub(super) abs_season: i64,
}

pub(super) fn apply_branch_mutations_ctx(
    db: &mut WorldDb,
    mctx: &ScriptedMutCtx<'_>,
    mutations: &OrdMap<String, Value>,
) {
    let ScriptedMutCtx {
        actors,
        sect_key,
        ev_id,
        year,
        season,
        abs_season,
    } = *mctx;
    if mutations.is_empty() {
        return;
    }

    let primary_actor = actors.first().copied();
    if let Some(pid) = primary_actor {
        if let Some(realm_slug) = mutations.get("realm").and_then(Value::as_str) {
            let target_r = realm_slug_to_index(realm_slug);
            if let Some(p) = db.people.get_mut(pid)
                && target_r > p.realm_index
            {
                p.realm_index = target_r;
                p.level = p.level.max(target_r * 3 + 1);
                p.level_peak = p.level_peak.max(p.level);
            }
        }
        if let Some(stg) = mutations.get("stage").and_then(Value::as_i64)
            && let Some(p) = db.people.get_mut(pid)
        {
            p.stage = p.stage.max(stg.clamp(0, 3));
        }
        if let Some(rank) = mutations.get("rank").and_then(Value::as_str)
            && let Some(p) = db.people.get_mut(pid)
        {
            p.sect_rank = Some(rank.to_owned());
        }
        if let Some(tech) = mutations.get("add_tech") {
            let tid = tech
                .get("tech")
                .or_else(|| tech.get("id"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let layer = tech.get("layer").and_then(Value::as_i64).unwrap_or(1);
            if !tid.is_empty()
                && let Some(p) = db.people.get_mut(pid)
            {
                let tid_key = tid.to_owned();
                if !p.techniques.contains_key(&tid_key) {
                    p.techniques.insert(
                        tid_key,
                        PersonTechRecord {
                            id: Some(tid.to_owned()),
                            level: Some(layer),
                            source: Some("scripted".to_owned()),
                            ..PersonTechRecord::default()
                        },
                    );
                }
            }
        }
        if let Some(traits) = mutations.get("grant_traits").and_then(Value::as_array)
            && let Some(p) = db.people.get_mut(pid)
        {
            for tv in traits {
                if let Some(ts) = tv.as_str() {
                    let s = Value::String(ts.to_owned());
                    if !p.traits.contains(&s) {
                        p.traits.push(s);
                    }
                }
            }
        }
        if let Some(coping) = mutations.get("set_coping").and_then(Value::as_str)
            && let Some(p) = db.people.get_mut(pid)
        {
            let nt = p.npc_traits.get_or_insert_with(Default::default);
            nt.coping = Some(CopingTraitRecord {
                id: coping.to_owned(),
                expires: -1,
                refreshes: 0,
                hardened: true,
            });
        }
        if let Some(dao) = mutations.get("awaken_dao").and_then(Value::as_str)
            && let Some(p) = db.people.get_mut(pid)
        {
            let mut ways = p
                .ways_unlocked
                .as_ref()
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            ways.insert(dao.to_owned(), Value::Bool(true));
            p.ways_unlocked = Some(Value::Object(ways));
        }
        if let Some(gear) = mutations.get("grant_gear") {
            grant_scripted_gear(db, pid, gear);
        }
        if let Some(phase) = mutations.get("portrait_phase").and_then(Value::as_str)
            && let Some(p) = db.people.get_mut(pid)
        {
            p.extras
                .insert("portrait_phase".to_owned(), Value::String(phase.to_owned()));
        }
        if let Some(home_cid) = mutations.get("home").and_then(Value::as_u64) {
            let pl_key = format!("l{home_cid}");
            if let Some(pl_id) = sim_state::parse_prefixed_id("l", &pl_key)
                && db.places.get(pl_id).is_some()
            {
                let _ = db.set_person_location(pid, Some(pl_id));
            }
        }
    }

    if let Some(ties) = mutations.get("ties_add").and_then(Value::as_array) {
        apply_ties_add(db, ties, abs_season);
    }
    if let Some(shock) = mutations.get("market_shock") {
        apply_market_shocks(db, shock, abs_season);
    }
    if let Some(rels) = mutations.get("sect_relations").and_then(Value::as_array) {
        apply_sect_relations(db, rels);
    }
    if let Some(war_start) = mutations.get("sect_war_start") {
        apply_sect_war_start(db, war_start, year, season);
    }
    if let Some(war_end) = mutations.get("sect_war_end") {
        apply_sect_war_end(db, war_end);
    }
    if let Some(qi) = mutations.get("region_qi_shift") {
        apply_region_qi_shift(db, qi, year, season, ev_id);
    }
    if let Some(loy) = mutations.get("vassal_loyalty") {
        apply_vassal_loyalty(db, loy, sect_key);
    }
    apply_rich_world_mutations(db, mutations, year, season, abs_season, ev_id);
}

pub(super) fn grant_scripted_gear(db: &mut WorldDb, pid: PersonId, gear: &Value) {
    if db.items_by_owner(&pid.to_string()).len() >= 64 {
        return;
    }
    let raw = db.alloc_id("items");
    let Some(iid) = ItemId::from_raw(raw) else {
        return;
    };
    let name_vi = gear
        .get("name_vi")
        .and_then(Value::as_str)
        .map(str::to_owned);
    let name_en = gear
        .get("name_en")
        .and_then(Value::as_str)
        .map(str::to_owned);
    let display = name_en
        .clone()
        .or_else(|| name_vi.clone())
        .unwrap_or_else(|| "Scripted Artifact".to_owned());
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(pid.to_string()),
            kind: Some("artifact".to_owned()),
            base: gear.get("base").and_then(Value::as_str).map(str::to_owned),
            element: gear
                .get("element")
                .and_then(Value::as_str)
                .map(str::to_owned),
            grade: gear.get("grade").and_then(Value::as_i64).or(Some(1)),
            tier: gear
                .get("grade")
                .and_then(Value::as_i64)
                .map(|g| (g + 1).clamp(1, 5)),
            name: Some(display),
            name_en,
            name_vi,
            authored_scripted: Some(true),
            qty: Some(1.0),
            value: Some(150.0),
            ..ItemRecord::default()
        },
    );
}

pub(super) fn apply_ties_add(db: &mut WorldDb, ties: &[Value], abs_season: i64) {
    for t in ties {
        let a_key = t.get("a").and_then(Value::as_str).unwrap_or("");
        let b_key = t.get("b").and_then(Value::as_str).unwrap_or("");
        let kind = t.get("kind").and_then(Value::as_str).unwrap_or("friend");
        let delta = t.get("delta").and_then(Value::as_i64).unwrap_or(15);
        let (Some(pa), Some(pb)) = (find_person_by_key(db, a_key), find_person_by_key(db, b_key))
        else {
            continue;
        };
        if pa == pb {
            continue;
        }
        enqueue_story_tie_op(db, kind, pa, pb, delta, abs_season, "scripted");
    }
}

pub(super) fn apply_sect_relations(db: &mut WorldDb, rels: &[Value]) {
    for r in rels {
        let a_key = r.get("a").and_then(Value::as_str).unwrap_or("");
        let b_key = r.get("b").and_then(Value::as_str).unwrap_or("");
        let delta = r.get("delta").and_then(Value::as_f64);
        let state = r
            .get("state")
            .or_else(|| r.get("relation"))
            .and_then(Value::as_str);
        if let (Some(sa), Some(sb)) = (find_sect_by_key(db, a_key), find_sect_by_key(db, b_key))
            && sa != sb
        {
            let (as_, bs_) = (sa.to_string(), sb.to_string());
            for (src, dst) in [(sa, bs_), (sb, as_)] {
                if let Some(s) = db.sects.get_mut(src) {
                    if let Some(d) = delta {
                        let mut att = s
                            .attitude
                            .as_ref()
                            .and_then(Value::as_object)
                            .cloned()
                            .unwrap_or_default();
                        let cur = att.get(&dst).and_then(Value::as_f64).unwrap_or(0.0);
                        att.insert(dst.clone(), json!((cur + d).clamp(-100.0, 100.0)));
                        s.attitude = Some(Value::Object(att));
                    }
                    if let Some(st) = state {
                        let mut m = s
                            .relation
                            .as_ref()
                            .and_then(Value::as_object)
                            .cloned()
                            .unwrap_or_default();
                        m.insert(dst, Value::String(st.to_owned()));
                        s.relation = Some(Value::Object(m));
                    }
                }
            }
        }
    }
}

pub(super) fn find_person_by_key(db: &WorldDb, key: &str) -> Option<PersonId> {
    if let Ok(pid) = key.parse::<PersonId>() {
        return db.people.get(pid).filter(|p| p.alive).map(|_| pid);
    }
    db.living().iter().copied().find(|&pid| {
        db.people
            .get(pid)
            .is_some_and(|p| p.alive && p.cast_key.as_deref() == Some(key))
    })
}

pub(super) fn find_sect_by_key(db: &WorldDb, key: &str) -> Option<SectId> {
    if let Ok(sid) = key.parse::<SectId>() {
        return db.sects.get(sid).map(|_| sid);
    }
    db.sects
        .iter()
        .find(|(_, s)| s.key == key || s.id == key)
        .map(|(id, _)| id)
}
