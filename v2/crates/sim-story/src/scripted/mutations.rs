//! Mutation executors for `world_scripted_events.json` (`256` events).
//!
//! Converts `sim_data::ScriptedEventDef` into runtime [`ScriptedEventDef`] and applies
//! defensive upgrade-only mutations to living cast members, sects, places, regions, and markets
//! without bypassing `MoneyLedger` or breaking `WorldDb::audit()`.

use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, SectId};
use sim_data::records_entities::CopingTraitRecord;
use sim_data::{DataVal, GameData, ScriptedEventDef as DataScripted};
use sim_state::WorldDb;

use crate::data_cache::{StoryTieOpts, enqueue_story_tie_op_opts};
use crate::events::convert::dataval_to_json;
use crate::events::effects_artifact::{AuthoredArtifactSpec, build_authored_artifact_item};
use crate::scripted::extra_mutations::{
    apply_market_shocks, apply_region_qi_shift, apply_rich_world_mutations, apply_sect_war_end,
    apply_sect_war_start, apply_vassal_loyalty,
};
use crate::scripted::world_ops::MarriageOutcome;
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
    let required_cast = e.requires_alive.clone();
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
            let chronicle_vi = b
                .chronicle
                .as_ref()
                .and_then(|c| c.get("vi").or_else(|| c.get("text_vi")))
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned();
            let chronicle_en = b
                .chronicle
                .as_ref()
                .and_then(|c| c.get("en").or_else(|| c.get("text_en")))
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned();
            let chronicle_people = b
                .chronicle
                .as_ref()
                .and_then(|c| c.get("people"))
                .and_then(DataVal::as_list)
                .map(|l| {
                    l.iter()
                        .filter_map(DataVal::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            let chronicle_sects = b
                .chronicle
                .as_ref()
                .and_then(|c| c.get("sects"))
                .and_then(DataVal::as_list)
                .map(|l| {
                    l.iter()
                        .filter_map(DataVal::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            let chronicle_place = b
                .chronicle
                .as_ref()
                .and_then(|c| c.get("place"))
                .filter(|v| !matches!(v, DataVal::Null))
                .map(dataval_to_json);
            let pact_fallback = b.pact_fallback.as_ref().map(dataval_to_json);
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
                chronicle_vi,
                chronicle_en,
                chronicle_people,
                chronicle_sects,
                chronicle_place,
                pact_fallback,
            }
        })
        .collect();
    ScriptedEventDef {
        id: e.id.clone(),
        year: e.year,
        season: e.season,
        cast_key: e.cast_key.clone(),
        required_cast,
        fallback_actors: e.fallback_actors.clone(),
        sect: e.sect.clone(),
        legacy_title_vi: e.legacy_title_vi.clone(),
        legacy_title_en: e.legacy_title_en.clone(),
        legacy_summary_vi: e.legacy_summary_vi.clone(),
        legacy_summary_en: e.legacy_summary_en.clone(),
        branches,
    }
}

/// Applies all authored mutations inside a fired scripted event branch.
pub(super) struct ScriptedMutCtx<'a> {
    pub(super) actors: &'a [PersonId],
    pub(super) actor_map: &'a OrdMap<String, PersonId>,
    pub(super) sect_key: Option<&'a str>,
    pub(super) ev_id: &'a str,
    pub(super) year: i32,
    pub(super) season: u32,
    pub(super) abs_season: i64,
    pub(super) claim_ref: &'a str,
    pub(super) skip_wedding_ties: bool,
}

fn resolve_actor_key(
    db: &WorldDb,
    actor_map: &OrdMap<String, PersonId>,
    key: &str,
) -> Option<PersonId> {
    if let Some(&pid) = actor_map.get(key)
        && db.people.get(pid).is_some_and(|p| p.alive)
    {
        return Some(pid);
    }
    find_person_by_key(db, key)
}

pub(super) fn apply_branch_mutations_ctx(
    db: &mut WorldDb,
    mctx: &ScriptedMutCtx<'_>,
    claims: &sim_world::tick_ctx::ActorClaims,
    mutations: &OrdMap<String, Value>,
) -> MarriageOutcome {
    let ScriptedMutCtx {
        actors,
        actor_map,
        sect_key,
        ev_id,
        year,
        season,
        abs_season,
        claim_ref,
        skip_wedding_ties,
    } = *mctx;
    if mutations.is_empty() {
        return MarriageOutcome::default();
    }

    if let Some(clear_flags) = mutations.get("clear_world_flags").and_then(Value::as_array) {
        for cf in clear_flags.iter().filter_map(Value::as_str) {
            if !cf.is_empty() {
                db.event_store.remove_flag(&format!("flag:world|{cf}"));
            }
        }
    }

    let primary_actor = mutations
        .get("person")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .and_then(|pk| resolve_actor_key(db, actor_map, pk))
        .or_else(|| actors.first().copied());
    if let Some(pid) = primary_actor {
        let req_realm = mutations.get("realm").and_then(resolve_realm_value);
        let req_stage = mutations
            .get("stage")
            .and_then(Value::as_i64)
            .map(|s| s.clamp(0, 3));
        if req_realm.is_some() || req_stage.is_some() {
            let cur_opt = db.people.get(pid).map(|p| (p.realm_index, p.stage));
            if let Some((cur_r, cur_st)) = cur_opt {
                let target_r = req_realm.unwrap_or(cur_r);
                let target_st = req_stage.unwrap_or(if target_r > cur_r { 0 } else { cur_st });
                if (target_r, target_st) > (cur_r, cur_st) {
                    let cached = crate::data_cache::story_data();
                    let floor_lv = sim_rules::cultivation::ladder::stage_first_level(
                        &cached.facts.rules,
                        target_r,
                        target_st,
                    )
                    .max(1);
                    let cur_r_base_life = cached.facts.realm_lifespan(cur_r);
                    let target_r_life = cached.facts.realm_lifespan(target_r);
                    let target_max_tv = cached
                        .facts
                        .rules
                        .realms
                        .iter()
                        .nth(target_r.max(0) as usize)
                        .and_then(|(_, _, r)| r.bottleneck_bar)
                        .filter(|v| *v > 0.0);
                    if let Some(p) = db.people.get_mut(pid) {
                        if target_r > cur_r {
                            let cur_r_life = (cur_r_base_life + p.lifespan_bonus).max(1.0);
                            if !p.is_beast && p.age >= 0.92 * cur_r_life {
                                p.aged_old = true;
                            }
                            p.extras.shift_remove("bt_fate");
                        }
                        p.realm_index = target_r;
                        p.stage = target_st;
                        p.level = p.level.max(floor_lv);
                        p.level_peak = p.level_peak.max(p.level);
                        p.extras.insert("lifespan".to_owned(), json!(target_r_life));
                        if let Some(mtv) = target_max_tv {
                            p.extras.insert("max_tu_vi".to_owned(), json!(mtv));
                        }
                        p.extras.shift_remove("at_bottleneck");
                        p.extras.shift_remove("tu_vi_cap_dirty");
                    }
                    db.mark_hook_dirty(pid);
                }
            }
        }
        if let Some(rank) = mutations.get("rank").and_then(Value::as_str)
            && let Some(p) = db.people.get_mut(pid)
            && p.sect_id.as_deref().is_some_and(|s| !s.is_empty())
        {
            let mapped = crate::data_cache::map_authored_rank(rank);
            let cur_ord = p
                .sect_rank
                .as_deref()
                .map_or(0, sim_world::sects::members::rank_order);
            let new_ord = sim_world::sects::members::rank_order(&mapped)
                .max(sim_world::sects::members::rank_order(rank));
            if p.sect_rank.is_none() || new_ord >= cur_ord {
                p.sect_rank = Some(mapped);
                p.authored_rank = Some(rank.to_owned());
            }
        }
        if let Some(tech) = mutations.get("add_tech") {
            let items: Vec<&Value> = match tech.as_array() {
                Some(arr) => arr.iter().collect(),
                None => vec![tech],
            };
            for t in items {
                let tid = t
                    .get("tech")
                    .or_else(|| t.get("id"))
                    .and_then(Value::as_str)
                    .unwrap_or("");
                let layer = t.get("layer").and_then(Value::as_i64).unwrap_or(1).max(1);
                if !tid.is_empty() {
                    crate::scripted::world_ops::grant_or_upgrade_tech(
                        db, pid, tid, layer, "scripted",
                    );
                }
            }
        }
        if let Some(traits) = mutations.get("grant_traits").and_then(Value::as_array) {
            for tv in traits {
                let (target_pid, tr_str, permanent, ttl) = match tv {
                    Value::String(s) => (Some(pid), Some(s.as_str()), true, None),
                    Value::Object(obj) => {
                        let idx =
                            obj.get("actor_idx").and_then(Value::as_u64).unwrap_or(0) as usize;
                        let perm = obj
                            .get("permanent")
                            .and_then(Value::as_bool)
                            .unwrap_or(true);
                        let ttl = obj
                            .get("expires_seasons")
                            .or_else(|| obj.get("ttl_seasons"))
                            .and_then(Value::as_i64);
                        (
                            actors.get(idx).copied().or(Some(pid)),
                            obj.get("trait").and_then(Value::as_str),
                            perm,
                            ttl,
                        )
                    }
                    _ => (None, None, true, None),
                };
                if let (Some(tpid), Some(ts)) = (target_pid, tr_str)
                    && !ts.is_empty()
                    && let Some(p) = db.people.get_mut(tpid)
                {
                    crate::data_cache::grant_person_trait(p, ts, permanent, ttl, abs_season);
                }
            }
        }
        if let Some(coping) = mutations.get("set_coping").and_then(Value::as_str)
            && let Some(p) = db.people.get_mut(pid)
        {
            let rules = &crate::data_cache::story_data().facts.rules;
            grant_coping_trait(p, rules, coping, abs_season);
        }
        if let Some(dao_val) = mutations.get("awaken_dao") {
            let (way_opt, facet_opt) = match dao_val {
                Value::String(s) => (Some(s.as_str()), None),
                Value::Object(obj) => (
                    obj.get("way_id").and_then(Value::as_str),
                    obj.get("facet").and_then(Value::as_str),
                ),
                _ => (None, None),
            };
            if let Some(way) = way_opt.filter(|s| !s.is_empty()) {
                let changed = if let Some(p) = db.people.get_mut(pid)
                    && crate::story_facts::unlock_way(p, way)
                {
                    if p.canonical_dao.as_deref().is_none_or(str::is_empty) {
                        p.canonical_dao = Some(way.to_owned());
                    }
                    if let Some(f) = facet_opt.filter(|s| !s.is_empty())
                        && p.dao_facet.as_deref().is_none_or(str::is_empty)
                    {
                        p.dao_facet = Some(f.to_owned());
                    }
                    true
                } else {
                    false
                };
                if changed {
                    db.mark_hook_dirty(pid);
                }
            }
        }
        if let Some(gear) = mutations.get("grant_gear") {
            match gear {
                Value::Array(list) => {
                    for (gidx, g) in list.iter().enumerate() {
                        let idx = g.get("actor_idx").and_then(Value::as_u64).unwrap_or(0) as usize;
                        let tpid = actors.get(idx).copied().unwrap_or(pid);
                        grant_scripted_gear(db, tpid, g, ev_id, gidx);
                    }
                }
                _ => grant_scripted_gear(db, pid, gear, ev_id, 0),
            }
        }
        if let Some(phase) = mutations.get("portrait_phase").and_then(Value::as_str)
            && let Some(p) = db.people.get_mut(pid)
        {
            p.extras
                .insert("portrait_phase".to_owned(), Value::String(phase.to_owned()));
        }
        if let Some(home_val) = mutations.get("home") {
            let resolved_pl = resolve_home_place(db, home_val);
            if let Some((pl_id, pl_key)) = resolved_pl {
                if let Some(p) = db.people.get_mut(pid) {
                    p.home_id = Some(pl_key);
                    if let Some(ag) = p.agent.as_mut().and_then(Value::as_object_mut) {
                        ag.remove("travel");
                    }
                }
                let _ = db.set_person_location(pid, Some(pl_id));
            }
        }
    }

    let mut ties_dao_lu_blocked = false;
    if let Some(ties) = mutations.get("ties_add").and_then(Value::as_array) {
        ties_dao_lu_blocked = apply_ties_add(db, actor_map, ties, abs_season, skip_wedding_ties);
    }
    if let Some(shock) = mutations.get("market_shock") {
        apply_market_shocks(db, shock, abs_season);
    }
    if let Some(rels) = mutations.get("sect_relations").and_then(Value::as_array) {
        apply_sect_relations(db, rels);
    }
    // Match v1 `scripted_world_events.gd:928-932`: end wars -> sect_diplomacy -> new wars.
    if let Some(war_end) = mutations.get("sect_war_end") {
        let _ = apply_sect_war_end(db, war_end);
    }
    if let Some(dip) = mutations.get("sect_diplomacy") {
        crate::scripted::world_ops::apply_sect_diplomacy(db, dip);
    }
    if let Some(war_start) = mutations.get("sect_war_start") {
        apply_sect_war_start(db, war_start, year, season);
    }
    if let Some(qi) = mutations.get("region_qi_shift") {
        apply_region_qi_shift(db, qi, year, season, ev_id);
    }
    if let Some(loy) = mutations.get("vassal_loyalty") {
        apply_vassal_loyalty(db, loy, sect_key);
    }
    let mut rm_out = apply_rich_world_mutations(
        db,
        &crate::scripted::world_ops::RichMutCtx {
            actor_map,
            year,
            season,
            abs_season,
            ev_id,
            claims,
            claim_ref,
            skip_wedding_ties,
        },
        mutations,
    );
    rm_out.blocked |= ties_dao_lu_blocked;
    rm_out
}

/// Applies coping trait duration, refresh-to-harden threshold, and hardened-refusal rules
/// matching v1 `npc_traits.gd:1895-1925` (`RC4A-P2-13` / `IC-W14-M2-06`).
pub(crate) fn grant_coping_trait(
    p: &mut sim_data::PersonRecord,
    gd: &GameData,
    coping_id: &str,
    abs_season: i64,
) {
    if coping_id.is_empty() {
        return;
    }
    if !gd.traits.is_empty() {
        let valid = gd
            .traits
            .get_by_key(coping_id)
            .is_some_and(|t| t.category == "coping");
        if !valid {
            return;
        }
    }
    let roll_v2 = gd.traits_meta.config.get("roll_v2");
    let fade_c = roll_v2
        .and_then(|r| r.get("coping_fade_seasons"))
        .and_then(DataVal::as_i64)
        .filter(|&v| v > 0)
        .unwrap_or(20);
    let harden_n = roll_v2
        .and_then(|r| r.get("coping_harden_refreshes"))
        .and_then(DataVal::as_i64)
        .filter(|&v| v > 0)
        .unwrap_or(3);
    let nt = p.npc_traits.get_or_insert_with(Default::default);
    match nt.coping.as_mut() {
        None => {
            nt.coping = Some(CopingTraitRecord {
                id: coping_id.to_owned(),
                expires: abs_season + fade_c,
                refreshes: 0,
                hardened: false,
            });
        }
        Some(cur) if cur.id == coping_id => {
            if !cur.hardened {
                cur.refreshes += 1;
                if cur.refreshes >= harden_n {
                    cur.hardened = true;
                    cur.expires = -1;
                } else {
                    cur.expires = abs_season + fade_c;
                }
            }
        }
        Some(cur) => {
            if !cur.hardened {
                *cur = CopingTraitRecord {
                    id: coping_id.to_owned(),
                    expires: abs_season + fade_c,
                    refreshes: 0,
                    hardened: false,
                };
            }
        }
    }
}

pub(super) fn grant_scripted_gear(
    db: &mut WorldDb,
    pid: PersonId,
    gear: &Value,
    ev_id: &str,
    idx: usize,
) {
    if db.items_by_owner(&pid.to_string()).len() >= 64 {
        return;
    }
    let rules = &crate::data_cache::story_data().facts.rules;
    let realm = db.people.get(pid).map_or(0, |p| p.realm_index);
    let mut lrng = GodotPcg32::keyed_str(&format!("swe_gear:{ev_id}:{pid}:{idx}"));
    let spec = AuthoredArtifactSpec {
        base: gear.get("base").and_then(Value::as_str),
        named: gear.get("named").and_then(Value::as_str),
        element: gear.get("element").and_then(Value::as_str),
        grade: gear.get("grade").and_then(Value::as_i64),
        tier: gear.get("tier").and_then(Value::as_i64),
        name_en: gear.get("name_en").and_then(Value::as_str),
        name_vi: gear.get("name_vi").and_then(Value::as_str),
        authored_scripted: true,
        require_valid_base: true,
    };
    let _ = build_authored_artifact_item(db, Some(rules), &mut lrng, pid, &spec, realm);
}

pub(super) fn apply_ties_add(
    db: &mut WorldDb,
    actor_map: &OrdMap<String, PersonId>,
    ties: &[Value],
    abs_season: i64,
    skip_wedding_ties: bool,
) -> bool {
    let mut dao_lu_blocked = false;
    for t in ties {
        let a_key = t.get("a").and_then(Value::as_str).unwrap_or("");
        let b_key = t.get("b").and_then(Value::as_str).unwrap_or("");
        let kind = t.get("kind").and_then(Value::as_str).unwrap_or("friend");
        let delta = t.get("delta").and_then(Value::as_i64).unwrap_or(15);
        let norm = kind.strip_prefix("pin_").unwrap_or(kind);
        if norm == "dao_lu" && skip_wedding_ties {
            dao_lu_blocked = true;
            continue;
        }
        let (Some(pa), Some(pb)) = (
            resolve_actor_key(db, actor_map, a_key),
            resolve_actor_key(db, actor_map, b_key),
        ) else {
            if norm == "dao_lu" {
                dao_lu_blocked = true;
            }
            continue;
        };
        if pa == pb {
            continue;
        }
        let allow_vow_break = t
            .get("allow_vow_break")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        let allow_taboo = t
            .get("allow_taboo")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        if norm == "dao_lu" {
            if !crate::cast_life::marriages::can_pair_marry_ex(
                db,
                pa,
                pb,
                db.ledger.player_id(),
                allow_vow_break,
            ) {
                dao_lu_blocked = true;
                continue;
            }
            crate::story_facts::set_synchronous_dao_lu(db, pa, pb);
        }
        enqueue_story_tie_op_opts(
            db,
            kind,
            pa,
            pb,
            StoryTieOpts {
                strength: delta,
                abs_season,
                cause_kind: "scripted",
                allow_taboo,
                authored: true,
                allow_vow_break,
            },
        );
    }
    dao_lu_blocked
}

fn resolve_realm_value(val: &Value) -> Option<i64> {
    let n_realms = crate::data_cache::story_data().facts.rules.realms.len();
    let max_idx = if n_realms > 0 { n_realms as i64 - 1 } else { 4 };
    if let Some(idx) = val.as_i64().or_else(|| val.as_f64().map(|f| f as i64)) {
        return (0..=max_idx).contains(&idx).then_some(idx);
    }
    let slug = val.as_str()?.trim();
    if let Ok(idx) = slug.parse::<i64>() {
        return (0..=max_idx).contains(&idx).then_some(idx);
    }
    match slug.to_ascii_lowercase().as_str() {
        "luyen_khi" | "qi_refining" => Some(0),
        "truc_co" | "foundation" | "foundation_establishment" => Some(1),
        "ket_dan" | "core_formation" => Some(2),
        "nguyen_anh" | "nascent_soul" => Some(3),
        "hoa_than" | "deity_transformation" => Some(4),
        _ => None,
    }
}

fn resolve_home_place(db: &WorldDb, val: &Value) -> Option<(sim_core::PlaceId, String)> {
    let cid_opt = val
        .as_u64()
        .map(|u| u as i64)
        .or_else(|| val.as_i64())
        .or_else(|| val.as_str().and_then(|s| s.trim().parse::<i64>().ok()));
    if let Some(cid) = cid_opt {
        return db
            .places
            .iter()
            .find(|(_, pl)| pl.continent_id == Some(cid))
            .map(|(id, pl)| (id, pl.id.clone()))
            .or_else(|| {
                let pl_key = format!("l{cid}");
                crate::data_cache::parse_place_id_any(&pl_key)
                    .filter(|id| db.places.get(*id).is_some())
                    .map(|id| (id, pl_key))
            });
    }
    let s = val.as_str()?.trim();
    let pl_id = crate::data_cache::parse_place_id_any(s)?;
    db.places.get(pl_id).map(|pl| (pl_id, pl.id.clone()))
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
