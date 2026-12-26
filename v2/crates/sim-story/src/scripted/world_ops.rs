//! World-level scripted mutations (`place_scar`, `great_project_start`, `trade_partnership`,
//! `royal_marriage`, `technique_dissemination`, `sect_diplomacy`) extracted from
//! `scripted::extra_mutations` to keep every file `<= 780` LOC.

use std::sync::Arc;

use serde_json::{Value, json};
use sim_core::{IdKey, ItemId, OrdMap, PersonId};
use sim_data::records_entities::{
    ItemAbilityEntry, ItemBonusEntry, PersonTechDefRecord, PersonTechRecord,
};
use sim_data::{DataVal, GreatProjectRecord, ItemRecord};
use sim_state::WorldDb;
use sim_world::provinces::map_change;
use sim_world::tick_ctx::ActorClaims;

use super::extra_mutations::{
    MarketShockSpec, apply_pairwise_sect_change_val, apply_price_shock_to_markets,
    apply_sect_war_end, resolve_market_id_for_sect,
};
use super::mutations::{find_person_by_key, find_sect_by_key};
use crate::data_cache::{StoryTieOpts, enqueue_story_tie_op_opts};
use crate::events::convert::dataval_to_json;

/// Resolves a numeric `continent_id` to its live `PlaceId` string (`pl.continent_id == Some(cid)`),
/// falling back to `l{cid}` only when present in `db.places`.
pub(super) fn resolve_place_by_cid(db: &WorldDb, cid: i64) -> Option<String> {
    db.places
        .iter()
        .find(|(_, pl)| pl.continent_id == Some(cid))
        .map(|(_, pl)| pl.id.clone())
        .or_else(|| {
            let key = format!("l{cid}");
            crate::data_cache::parse_place_id_any(&key)
                .filter(|id| db.places.get(*id).is_some())
                .map(|_| key)
        })
}

/// Outcome of marriage & diplomatic pact mutations in a scripted branch (`RC4A-P1-11`).
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub(super) struct MarriageOutcome {
    pub(super) blocked: bool,
    pub(super) diplomatic_pacts: usize,
}

/// Context for [`apply_rich_world_mutations`].
pub(super) struct RichMutCtx<'a> {
    pub(super) actor_map: &'a OrdMap<String, PersonId>,
    pub(super) year: i32,
    pub(super) season: u32,
    pub(super) abs_season: i64,
    pub(super) ev_id: &'a str,
    pub(super) claims: &'a ActorClaims,
    pub(super) claim_ref: &'a str,
    pub(super) skip_wedding_ties: bool,
}

/// Applies array-or-object `sect_diplomacy` mutations (invoked after `sect_war_end` and before
/// `sect_war_start` to match v1 `scripted_world_events.gd:928-932`).
pub(super) fn apply_sect_diplomacy(db: &mut WorldDb, val: &Value) {
    let items: Vec<&Value> = val
        .as_array()
        .map(|a| a.iter().collect())
        .unwrap_or_else(|| vec![val]);
    for d in items {
        let rel = d.get("relation").and_then(Value::as_str);
        let att_d = d
            .get("attitude_delta")
            .or_else(|| d.get("delta"))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        let grudge_d = d.get("grudge_delta").and_then(Value::as_f64).unwrap_or(0.0);
        let truce_s = d.get("truce_seasons").and_then(Value::as_i64).unwrap_or(0);
        apply_pairwise_sect_change_val(
            db,
            d,
            rel,
            att_d,
            grudge_d,
            (truce_s > 0).then_some(truce_s),
        );
    }
}

/// Applies `place_scar`, `great_project_start`, `trade_partnership`, `royal_marriage`,
/// `technique_dissemination`, and `sect_diplomacy` directly to live world state.
pub(super) fn apply_rich_world_mutations(
    db: &mut WorldDb,
    rctx: &RichMutCtx<'_>,
    mutations: &OrdMap<String, Value>,
) -> MarriageOutcome {
    let RichMutCtx {
        actor_map,
        year,
        season,
        abs_season,
        ev_id,
        claims,
        claim_ref,
        skip_wedding_ties,
    } = *rctx;
    let mut out = MarriageOutcome::default();
    if let Some(val) = mutations.get("place_scar") {
        let items: Vec<&Value> = val
            .as_array()
            .map(|a| a.iter().collect())
            .unwrap_or_else(|| vec![val]);
        for sc in items {
            let Some(cid) = sc.get("place").and_then(Value::as_i64) else {
                continue;
            };
            let Some(pl_id) = resolve_place_by_cid(db, cid) else {
                continue;
            };
            let d_density = sc.get("d_density").and_then(Value::as_f64).unwrap_or(-0.04);
            let cause = sc.get("cause").and_then(Value::as_str).unwrap_or(ev_id);
            let mut push = OrdMap::new();
            if let Some(po) = sc.get("push").and_then(Value::as_object) {
                for (k, v) in po {
                    if let Some(f) = v.as_f64() {
                        push.insert(k.clone(), f);
                    }
                }
            }
            let _ = map_change::scar(db, &pl_id, d_density, &push, year, season, cause);
        }
    }
    if let Some(val) = mutations.get("great_project_start") {
        let items: Vec<&Value> = val
            .as_array()
            .map(|a| a.iter().collect())
            .unwrap_or_else(|| vec![val]);
        let rules = &crate::data_cache::story_data().facts.rules;
        for gp in items {
            let Some(cid) = gp.get("place").and_then(Value::as_i64) else {
                continue;
            };
            let Some(pl_id) = resolve_place_by_cid(db, cid) else {
                continue;
            };
            if db.great_projects.contains_key(&pl_id) {
                continue;
            }
            let kind = gp
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or("thien_the");
            if !rules.great_projects.kinds.is_empty()
                && sim_world::provinces::great_projects::project_kind_def(rules, kind).is_none()
            {
                continue;
            }
            let (continent_id, province_id) = crate::data_cache::parse_place_id_any(&pl_id)
                .and_then(|pid| db.places.get(pid))
                .map_or((cid, String::new()), |pl| {
                    (
                        pl.continent_id.unwrap_or(cid),
                        pl.province_id.clone().unwrap_or_default(),
                    )
                });
            // Reject active project collision in the same province (`RC4A-P2-11`).
            if !province_id.is_empty()
                && db.great_projects.values().any(|ex| {
                    ex.province_id == province_id
                        && !matches!(ex.work_phase.as_str(), "" | "idle" | "completed")
                })
            {
                continue;
            }
            let sect_spec = gp
                .get("sect")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty());
            let founder_sect_id = if let Some(sk) = sect_spec {
                let Some(sid) = find_sect_by_key(db, sk) else {
                    continue;
                };
                if !db
                    .sects
                    .get(sid)
                    .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
                {
                    continue;
                }
                Some(sid.to_string())
            } else {
                None
            };
            let stage_1_cost = gp
                .get("target_cost")
                .and_then(Value::as_f64)
                .filter(|c| *c > 0.0)
                .unwrap_or_else(|| {
                    sim_world::provinces::great_projects::stage_upgrade_cost(rules, kind, 1)
                });
            let build_seasons = sim_world::provinces::great_projects::project_kind_def(rules, kind)
                .and_then(|def| def.fields.get("seas0"))
                .and_then(DataVal::as_i64)
                .filter(|&s| s > 0)
                .unwrap_or(2);
            let cause = gp.get("cause").and_then(Value::as_str).unwrap_or(ev_id);
            let mut rec = GreatProjectRecord {
                id: pl_id.clone(),
                place_id: pl_id.clone(),
                continent_id,
                province_id,
                kind: kind.to_owned(),
                founder_sect_id,
                stage: 0,
                standing_state: "unbuilt".to_owned(),
                work_phase: "funding".to_owned(),
                work_mode: "stage".to_owned(),
                target_cost: stage_1_cost,
                seasons_left: build_seasons,
                ..GreatProjectRecord::default()
            };
            rec.extras.insert("cause".to_owned(), json!(cause));
            if let Some(sk) = sect_spec {
                rec.extras.insert("patron_sect".to_owned(), json!(sk));
            }
            db.great_projects.insert(pl_id, rec);
        }
    }
    if let Some(val) = mutations.get("trade_partnership") {
        let items: Vec<&Value> = val
            .as_array()
            .map(|a| a.iter().collect())
            .unwrap_or_else(|| vec![val]);
        let facts = crate::data_cache::story_data();
        for tp in items {
            let att_d = tp
                .get("attitude_delta")
                .and_then(Value::as_f64)
                .unwrap_or(18.0);
            let rel = tp
                .get("set_pact")
                .and_then(Value::as_bool)
                .filter(|&b| b)
                .map(|_| "pact");
            apply_pairwise_sect_change_val(db, tp, rel, att_d, 0.0, None);
            let gk = tp
                .get("good_kind")
                .or_else(|| tp.get("class_id"))
                .and_then(Value::as_str)
                .unwrap_or("herb");
            let delta = tp
                .get("delta")
                .and_then(Value::as_f64)
                .unwrap_or(-0.12)
                .clamp(-0.35, 0.35);
            let dur = tp
                .get("duration_seasons")
                .and_then(Value::as_i64)
                .unwrap_or(6)
                .clamp(1, 12);
            let (p_min, p_max) = facts.facts.price_band(gk);
            let a_mk = tp
                .get("a")
                .and_then(Value::as_str)
                .and_then(|sk| find_sect_by_key(db, sk))
                .and_then(|sid| resolve_market_id_for_sect(db, sid));
            let b_mk = tp
                .get("b")
                .and_then(Value::as_str)
                .and_then(|sk| find_sect_by_key(db, sk))
                .and_then(|sid| resolve_market_id_for_sect(db, sid));
            if let Some(ref m) = a_mk {
                apply_price_shock_to_markets(
                    db,
                    &MarketShockSpec {
                        only_mk: Some(m),
                        gk,
                        delta,
                        dur,
                        abs_season,
                        p_min,
                        p_max,
                    },
                );
            }
            if let Some(ref m) = b_mk
                && a_mk.as_deref() != Some(m.as_str())
            {
                apply_price_shock_to_markets(
                    db,
                    &MarketShockSpec {
                        only_mk: Some(m),
                        gk,
                        delta,
                        dur,
                        abs_season,
                        p_min,
                        p_max,
                    },
                );
            }
        }
    }
    if let Some(val) = mutations.get("royal_marriage") {
        let rm_out =
            apply_royal_marriage_entries(db, actor_map, val, abs_season, !skip_wedding_ties);
        out.blocked |= rm_out.blocked;
        out.diplomatic_pacts += rm_out.diplomatic_pacts;
    }
    if let Some(val) = mutations.get("technique_dissemination") {
        apply_technique_dissemination(db, actor_map, val, claims, claim_ref, abs_season);
    }
    out
}

fn peek_person_sect_any_liveness(
    db: &WorldDb,
    actor_map: &OrdMap<String, PersonId>,
    key: &str,
) -> Option<String> {
    if key.is_empty() {
        return None;
    }
    if let Some(&pid) = actor_map.get(key)
        && let Some(sid) = db
            .people
            .get(pid)
            .and_then(|p| p.sect_id.as_deref())
            .filter(|s| !s.is_empty())
    {
        return Some(sid.to_owned());
    }
    if let Ok(pid) = key.parse::<PersonId>() {
        return db
            .people
            .get(pid)
            .and_then(|p| p.sect_id.clone())
            .filter(|s| !s.is_empty());
    }
    db.people
        .iter()
        .find(|(_, p)| p.cast_key.as_deref() == Some(key))
        .and_then(|(_, p)| p.sect_id.clone())
        .filter(|s| !s.is_empty())
}

/// Read-only count of distinct active-sect diplomatic pacts eligible under `royal_marriage`
/// (including dead spouses' `sect_id`; `RC15-4A-P2-03`).
pub(super) fn count_royal_marriage_pacts(
    db: &WorldDb,
    actor_map: &OrdMap<String, PersonId>,
    mutations: &OrdMap<String, Value>,
) -> usize {
    let Some(val) = mutations.get("royal_marriage") else {
        return 0;
    };
    let items: Vec<&Value> = val
        .as_array()
        .map(|a| a.iter().collect())
        .unwrap_or_else(|| vec![val]);
    let mut count = 0usize;
    for rm in items {
        let sa_k = rm.get("spouse_a").and_then(Value::as_str).unwrap_or("");
        let sb_k = rm.get("spouse_b").and_then(Value::as_str).unwrap_or("");
        let sect_a_fb = rm
            .get("sect_a")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .or_else(|| peek_person_sect_any_liveness(db, actor_map, sa_k));
        let sect_b_fb = rm
            .get("sect_b")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .or_else(|| peek_person_sect_any_liveness(db, actor_map, sb_k));
        let (Some(sa_id), Some(sb_id)) = (
            sect_a_fb.as_deref().and_then(|k| find_sect_by_key(db, k)),
            sect_b_fb.as_deref().and_then(|k| find_sect_by_key(db, k)),
        ) else {
            continue;
        };
        if sa_id != sb_id
            && db
                .sects
                .get(sa_id)
                .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
            && db
                .sects
                .get(sb_id)
                .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
        {
            count += 1;
        }
    }
    count
}

fn apply_royal_marriage_entries(
    db: &mut WorldDb,
    actor_map: &OrdMap<String, PersonId>,
    val: &Value,
    abs_season: i64,
    attempt_wedding: bool,
) -> MarriageOutcome {
    let mut out = MarriageOutcome::default();
    let items: Vec<&Value> = val
        .as_array()
        .map(|a| a.iter().collect())
        .unwrap_or_else(|| vec![val]);
    for rm in items {
        let sa_k = rm.get("spouse_a").and_then(Value::as_str).unwrap_or("");
        let sb_k = rm.get("spouse_b").and_then(Value::as_str).unwrap_or("");
        let guard_player = rm
            .get("respect_player_guardrail")
            .and_then(Value::as_bool)
            .unwrap_or(true);
        let player_id = guard_player.then(|| db.ledger.player_id()).flatten();
        let pa_opt = actor_map
            .get(sa_k)
            .copied()
            .filter(|id| db.people.get(*id).is_some_and(|p| p.alive))
            .or_else(|| find_person_by_key(db, sa_k));
        let pb_opt = actor_map
            .get(sb_k)
            .copied()
            .filter(|id| db.people.get(*id).is_some_and(|p| p.alive))
            .or_else(|| find_person_by_key(db, sb_k));
        let allow_vow = rm
            .get("allow_vow_break")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        let sect_a_fb = rm
            .get("sect_a")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .or_else(|| peek_person_sect_any_liveness(db, actor_map, sa_k));
        let sect_b_fb = rm
            .get("sect_b")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .or_else(|| peek_person_sect_any_liveness(db, actor_map, sb_k));
        if attempt_wedding {
            let pair_ok = match (pa_opt, pb_opt) {
                (Some(pa), Some(pb))
                    if crate::cast_life::marriages::can_pair_marry_ex(
                        db, pa, pb, player_id, allow_vow,
                    ) =>
                {
                    Some((pa, pb))
                }
                _ => None,
            };
            if let Some((pa, pb)) = pair_ok {
                crate::story_facts::set_synchronous_dao_lu(db, pa, pb);
                enqueue_story_tie_op_opts(
                    db,
                    "pinned",
                    pa,
                    pb,
                    StoryTieOpts {
                        strength: 0,
                        abs_season,
                        cause_kind: "royal_marriage",
                        allow_taboo: false,
                        authored: true,
                        allow_vow_break: allow_vow,
                    },
                );
            } else {
                out.blocked = true;
            }
        } else {
            out.blocked = true;
        }
        // Mirror v1 `scripted_world_events.gd:1322-1342`: ALWAYS execute diplomatic pact/war-end
        // whenever BOTH `sect_a` and `sect_b` are distinct active sects (even without authored
        // `pact_fallback` key).
        let (Some(sa_id), Some(sb_id)) = (
            sect_a_fb.as_deref().and_then(|k| find_sect_by_key(db, k)),
            sect_b_fb.as_deref().and_then(|k| find_sect_by_key(db, k)),
        ) else {
            continue;
        };
        let both_active = sa_id != sb_id
            && db
                .sects
                .get(sa_id)
                .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
            && db
                .sects
                .get(sb_id)
                .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active");
        if !both_active {
            continue;
        }
        let sa_s = sa_id.to_string();
        let sb_s = sb_id.to_string();
        let set_pact = rm.get("set_pact").and_then(Value::as_bool).unwrap_or(true);
        let truce_s = rm
            .get("truce_seasons")
            .and_then(Value::as_i64)
            .unwrap_or(16)
            .max(0);
        let war_ended = if rm.get("end_war").and_then(Value::as_bool).unwrap_or(true) {
            let pair = json!({
                "a": sa_s,
                "b": sb_s,
                "relation": if set_pact { "pact" } else { "truce" },
                "truce_seasons": truce_s,
            });
            apply_sect_war_end(db, &pair)
        } else {
            false
        };
        let att_d = rm
            .get("attitude_delta")
            .and_then(Value::as_f64)
            .unwrap_or(25.0);
        // Set `"truce"` ONLY when `!set_pact && war_ended && truce_s > 0`, else `"peace"` (`RC4A-P3-06`).
        let rel = if set_pact {
            "pact"
        } else if war_ended && truce_s > 0 {
            "truce"
        } else {
            "peace"
        };
        let target_truce = if rel == "truce" {
            Some(truce_s)
        } else {
            Some(0)
        };
        let s_pair = json!({ "a": sa_s, "b": sb_s });
        apply_pairwise_sect_change_val(db, &s_pair, Some(rel), att_d, -25.0, target_truce);
        out.diplomatic_pacts += 1;
    }
    out
}

fn apply_technique_dissemination(
    db: &mut WorldDb,
    actor_map: &OrdMap<String, PersonId>,
    val: &Value,
    claims: &ActorClaims,
    claim_ref: &str,
    abs_season: i64,
) {
    let items: Vec<&Value> = val
        .as_array()
        .map(|a| a.iter().collect())
        .unwrap_or_else(|| vec![val]);
    for td in items {
        let tid = td
            .get("tech_id")
            .or_else(|| td.get("tech"))
            .and_then(Value::as_str)
            .unwrap_or("");
        if tid.is_empty() {
            continue;
        }
        let layer = td.get("layer").and_then(Value::as_i64).unwrap_or(1).max(1);
        let disc_layer = (layer - 1).max(1);
        // Match v1 `scripted_world_events.gd:1591`: clamp recipients to `0..=8` (default `4`).
        let max_rec = td
            .get("recipients")
            .and_then(Value::as_i64)
            .unwrap_or(4)
            .clamp(0, 8) as usize;
        let inventor = td
            .get("inventor")
            .and_then(Value::as_str)
            .and_then(|inv_k| {
                actor_map
                    .get(inv_k)
                    .copied()
                    .filter(|id| {
                        db.people
                            .get(*id)
                            .is_some_and(|p| p.alive && !p.is_player && !p.is_beast)
                    })
                    .or_else(|| {
                        find_person_by_key(db, inv_k).filter(|id| {
                            db.people
                                .get(*id)
                                .is_some_and(|p| !p.is_player && !p.is_beast)
                        })
                    })
            });
        if let Some(inv_pid) = inventor {
            grant_or_upgrade_tech(db, inv_pid, tid, layer, "dissemination");
        }
        let sect_opt = td
            .get("sect")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .and_then(|sk| find_sect_by_key(db, sk))
            .or_else(|| {
                inventor
                    .and_then(|pid| db.people.get(pid))
                    .and_then(sim_data::PersonRecord::parsed_sect_id)
            });
        if let Some(sid) = sect_opt
            && max_rec > 0
        {
            let tid_owned = tid.to_owned();
            let mut disciples: Vec<(i64, PersonId)> = db
                .by_sect(sid)
                .iter()
                .copied()
                .filter_map(|pid| {
                    if Some(pid) == inventor
                        || crate::events::validator::is_actor_claimed_synced(
                            db,
                            claims,
                            pid,
                            Some(claim_ref),
                            abs_season,
                        )
                    {
                        return None;
                    }
                    let p = db.people.get(pid)?;
                    if !p.alive
                        || p.is_player
                        || p.is_beast
                        || p.techniques.contains_key(&tid_owned)
                    {
                        return None;
                    }
                    Some((p.realm_index, pid))
                })
                .collect();
            disciples.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));
            for (_, pid) in disciples.into_iter().take(max_rec) {
                grant_or_upgrade_tech(db, pid, tid, disc_layer, "dissemination");
            }
        }
    }
}

pub(crate) fn grant_or_upgrade_tech(
    db: &mut WorldDb,
    pid: PersonId,
    tid: &str,
    layer: i64,
    source: &str,
) {
    let rules = &crate::data_cache::story_data().facts.rules;
    let tpl_opt = rules.items_cong_phap.templates.get_by_key(tid).cloned();
    // Skip unknown tech IDs when catalogue is loaded so `PersonTechRecord { def: None }` stubs are never created (`RC4A-P3-05`).
    if !rules.items_cong_phap.templates.is_empty() && tpl_opt.is_none() {
        return;
    }
    let max_layers = tpl_opt
        .as_ref()
        .and_then(|t| {
            t.layers
                .as_i64()
                .or_else(|| t.layers.as_list().map(|l| l.len() as i64))
        })
        .unwrap_or(9)
        .max(1);
    let clamped_layer = layer.clamp(1, max_layers);
    let key = tid.to_owned();
    let already_has = db
        .people
        .get(pid)
        .is_some_and(|p| p.techniques.contains_key(&key));
    if already_has {
        if let Some(p) = db.people.get_mut(pid)
            && let Some(existing) = p.techniques.get_mut(&key)
        {
            let cur_l = existing.layer.or(existing.level).unwrap_or(0);
            if clamped_layer > cur_l {
                existing.layer = Some(clamped_layer);
                existing.level = Some(clamped_layer);
                db.mark_hook_dirty(pid);
            }
        }
        return;
    }
    let def_arc = tpl_opt.as_ref().map(|tpl| {
        let names = match &tpl.names {
            DataVal::List(l) => l
                .iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect(),
            DataVal::Str(s) => vec![s.clone()],
            _ => Vec::new(),
        };
        let bonuses = tpl
            .bonuses
            .iter()
            .filter_map(|b| {
                Some(ItemBonusEntry {
                    stat: b.get("stat")?.as_str()?.to_owned(),
                    value: b.get("value").and_then(DataVal::as_f64).unwrap_or(0.0),
                })
            })
            .collect();
        let abilities = tpl
            .abilities
            .iter()
            .filter_map(|a| {
                Some(ItemAbilityEntry {
                    ability_id: a
                        .get("ability_id")
                        .or_else(|| a.get("id"))?
                        .as_str()?
                        .to_owned(),
                    unlock_layer: a
                        .get("unlock_layer")
                        .and_then(DataVal::as_f64)
                        .unwrap_or(1.0),
                })
            })
            .collect();
        let passives =
            (!tpl.passives.is_empty()).then(|| tpl.passives.iter().map(dataval_to_json).collect());
        let effects = tpl.effects.iter().map(dataval_to_json).collect();
        let seal_clusters = tpl.seal_clusters.iter().map(dataval_to_json).collect();
        let origin = tpl.origin.as_str().unwrap_or(source).to_owned();
        Arc::new(PersonTechDefRecord {
            tech_id: tpl.id.clone(),
            name: tpl.name.clone(),
            tier: i64::from(tpl.tier),
            tech_kind: tpl.tech_kind.clone(),
            layers: max_layers,
            names,
            origin,
            abilities,
            bonuses,
            effects,
            passives,
            seal_clusters,
            ..PersonTechDefRecord::default()
        })
    });
    if let Some(tpl) = tpl_opt.as_ref()
        && let Some(iid) = ItemId::from_raw(db.alloc_id("items"))
    {
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some(pid.to_string()),
                kind: Some("cong_phap".to_owned()),
                template_id: Some(tpl.id.clone()),
                name: Some(tpl.name.clone()),
                tier: Some(i64::from(tpl.tier)),
                tech_kind: (!tpl.tech_kind.is_empty()).then(|| tpl.tech_kind.clone()),
                layers: Some(max_layers),
                origin: Some(dataval_to_json(&tpl.origin)),
                qty: Some(1.0),
                value: Some(100.0 * f64::from(tpl.tier.max(1))),
                ..ItemRecord::default()
            },
        );
    }
    if let Some(p) = db.people.get_mut(pid) {
        p.techniques.insert(
            key,
            PersonTechRecord {
                id: Some(tid.to_owned()),
                layer: Some(clamped_layer),
                level: Some(clamped_layer),
                source: Some(source.to_owned()),
                def: def_arc,
                ..PersonTechRecord::default()
            },
        );
    }
    db.mark_hook_dirty(pid);
}
