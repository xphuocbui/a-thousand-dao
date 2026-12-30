//! Extended interaction effect handlers (`copy_manual`, `run_threat`, `wager_stones`,
//! `guide_place`, `trade_curio_debt`) extracted from `interaction::verb_effects` to keep
//! every file well under `780` LOC.

use serde_json::{Value, json};
use sim_core::{ItemId, PersonId};
use sim_data::{DataVal, EventFlagRecord};
use sim_state::{MoneyCause, WorldDb};

use crate::data_cache::enqueue_story_tie_op;
use crate::interaction::reqs::effective_item_rarity;
use crate::interaction::verb_effects::EffCtx;
use crate::interaction::verb_manuals::{
    curio_excluded, holder_for, teachable_manuals, trait_weight_min, trait_weight_tags,
};
use crate::interaction::verb_prevalidate::parse_positive_amount_param;
use crate::interaction::verbs::VerbExecReq;
use crate::quests::stage_items::is_item_natal;

pub(super) fn apply_copy_manual(
    req: &mut VerbExecReq<'_>,
    ec: &EffCtx<'_>,
) -> Option<&'static str> {
    let tid = req.param.and_then(|p| p.trim().strip_prefix("manual:"))?;
    let cd_id = format!("flag:{}|teach_yr_{}_{}", req.actor_id, req.npc_id, req.year);
    if req.db.event_store.get_flag(&cd_id).is_some_and(|r| {
        r.expires_season
            .is_none_or(|exp| exp < 0 || exp > req.abs_season)
    }) {
        return Some("teach_yearly_limit");
    }
    if !teachable_manuals(ec.actor, ec.npc).iter().any(|t| t == tid) {
        return Some("manual_not_offered");
    }
    let Some(iid) = ItemId::from_u32(req.db.alloc_id("items")) else {
        return Some("item_alloc_failed");
    };
    let cp = crate::data_cache::get_cached_story_data().and_then(|c| {
        c.facts
            .rules
            .items_cong_phap
            .templates
            .get_by_key(tid)
            .cloned()
    });
    // `items_cong_phap.tiers` is 0-indexed (`0..=3`); honor `def.tier == 0` too (`RC15-4B-P2-07`).
    let npc_tech_def = ec.npc.techniques.get(tid).and_then(|t| t.def.as_ref());
    let tier = if let Some(def) = npc_tech_def
        && def.tier >= 0
    {
        def.tier.clamp(0, 3)
    } else if let Some(ref c) = cp {
        i64::from(c.tier).clamp(0, 3)
    } else {
        ec.npc.realm_index.clamp(0, 3)
    };
    let val = crate::data_cache::get_cached_story_data()
        .and_then(|c| {
            c.facts
                .rules
                .items_cong_phap
                .tiers
                .get(tier as usize)
                .and_then(|t| t.get("value"))
                .and_then(DataVal::as_f64)
        })
        .unwrap_or(50.0 * ((tier + 1) as f64));
    let mut rec = sim_data::ItemRecord {
        id: iid.to_string(),
        owner_id: Some(req.actor_id.to_string()),
        kind: Some("cong_phap".to_owned()),
        template_id: Some(tid.to_owned()),
        tech_id: Some(tid.to_owned()),
        name: Some(
            cp.as_ref()
                .map_or_else(|| tid.to_owned(), |c| c.name.clone()),
        ),
        tier: Some(tier),
        qty: Some(1.0),
        value: Some(val),
        ..sim_data::ItemRecord::default()
    };
    // Populate typed `ItemRecord` fields from `CongPhapDef` and `PersonTechDefRecord` (`RC504-P0-08`).
    if let Some(c) = cp {
        rec.tech_kind = Some(c.tech_kind);
        rec.layers = c.layers.as_i64();
        rec.bonuses = Some(
            c.bonuses
                .iter()
                .filter_map(|b| {
                    Some(sim_data::ItemBonusEntry {
                        stat: b.get("stat")?.as_str()?.to_owned(),
                        value: b.get("value").and_then(DataVal::as_f64).unwrap_or(0.0),
                    })
                })
                .collect(),
        );
        rec.abilities = Some(
            c.abilities
                .iter()
                .filter_map(|a| {
                    Some(sim_data::ItemAbilityEntry {
                        ability_id: a.get("ability_id")?.as_str()?.to_owned(),
                        unlock_layer: a
                            .get("unlock_layer")
                            .and_then(DataVal::as_f64)
                            .unwrap_or(0.0),
                    })
                })
                .collect(),
        );
        rec.passives = Some(Value::Array(
            c.passives
                .iter()
                .map(crate::events::convert::dataval_to_json)
                .collect(),
        ));
        rec.effects = Some(Value::Array(
            c.effects
                .iter()
                .map(crate::events::convert::dataval_to_json)
                .collect(),
        ));
        rec.seal_clusters = Some(Value::Array(
            c.seal_clusters
                .iter()
                .map(crate::events::convert::dataval_to_json)
                .collect(),
        ));
    }
    if let Some(def) = npc_tech_def {
        if !def.name.is_empty() {
            rec.name = Some(def.name.clone());
        }
        if def.tier >= 0 {
            rec.tier = Some(def.tier.clamp(0, 3));
        }
        if !def.tier_name.is_empty() {
            rec.tier_name = Some(def.tier_name.clone());
        }
        if !def.tech_kind.is_empty() {
            rec.tech_kind = Some(def.tech_kind.clone());
        }
        if def.layers > 0 {
            rec.layers = Some(def.layers);
        }
        if !def.names.is_empty() {
            rec.names = Some(json!(def.names));
        }
        if !def.origin.is_empty() {
            rec.origin = Some(Value::String(def.origin.clone()));
        }
        if def.adapted_copy {
            rec.adapted_copy = Some(true);
        }
        if !def.bonuses.is_empty() {
            rec.bonuses = Some(def.bonuses.clone());
        }
        if !def.abilities.is_empty() {
            rec.abilities = Some(def.abilities.clone());
        }
        if let Some(ref p) = def.passives {
            rec.passives = Some(Value::Array(p.clone()));
        }
        if !def.effects.is_empty() {
            rec.effects = Some(Value::Array(def.effects.clone()));
        }
        if !def.seal_clusters.is_empty() {
            rec.seal_clusters = Some(Value::Array(def.seal_clusters.clone()));
        }
    }
    req.db.upsert_item(iid, rec);
    req.db.event_store.set_flag(EventFlagRecord {
        id: cd_id,
        kind: "flag".to_owned(),
        scope_id: req.actor_id.to_string(),
        name: format!("teach_yr_{}_{}", req.npc_id, req.year),
        value: Value::Bool(true),
        expires_season: Some(req.abs_season + 4),
        ..EventFlagRecord::default()
    });
    None
}

pub(super) fn apply_run_threat(req: &mut VerbExecReq<'_>, eff: &DataVal, ec: &mut EffCtx<'_>) {
    let k = |name: &str, d: f64| {
        req.interactions
            .knobs
            .get(name)
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let a_pow = ec
        .actor
        .power
        .unwrap_or(15.0 * (ec.actor.realm_index + 1) as f64);
    let n_pow = ec
        .npc
        .power
        .unwrap_or(15.0 * (ec.npc.realm_index + 1) as f64);
    let q = a_pow / (a_pow + n_pow).max(1.0);
    let m_caut = trait_weight_min(ec.npc, "cautious").max(0.1);
    let p_win = (q + k("k_th", 0.10) * (sim_core::gmath::ln(m_caut) / core::f64::consts::LN_2))
        .clamp(k("threat_p_min", 0.05), k("threat_p_max", 0.95));
    let wseed = req
        .db
        .world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("seed"))
        .and_then(Value::as_u64)
        .unwrap_or(0);
    let mut trng = sim_core::GodotPcg32::keyed(
        wseed,
        &format!("threat:{}:{}:{}", req.actor_id, req.npc_id, req.abs_season),
    );
    if f64::from(trng.randf()) < p_win {
        let from = holder_for(req.db, req.npc_id);
        let to = holder_for(req.db, req.actor_id);
        let w_r =
            crate::events::effects_items::lookup_budget(None, ec.npc.realm_index, "linh_thach_max")
                .max(80.0);
        let share = eff
            .get("yield_share")
            .and_then(DataVal::as_f64)
            .unwrap_or(0.25);
        let amt = (w_r * share)
            .floor()
            .min(req.db.ledger.balance(&from).max(0.0));
        if amt > 0.0
            && let Ok(p) =
                req.db
                    .ledger
                    .transfer(&from, &to, amt, &MoneyCause::Moved("threat".to_owned()))
        {
            *ec.moved += p;
        }
        let enmity = eff
            .get("enmity_gain")
            .and_then(DataVal::as_i64)
            .unwrap_or(20);
        enqueue_story_tie_op(
            req.db,
            "soft_enmity",
            req.npc_id,
            req.actor_id,
            enmity,
            req.abs_season,
            "threaten",
        );
        *ec.delta_att += eff
            .get("success_att")
            .and_then(DataVal::as_i64)
            .unwrap_or(-25);
        *ec.result_override = Some("accept");
    } else {
        *ec.delta_att += eff.get("fail_att").and_then(DataVal::as_i64).unwrap_or(-15);
        // Honor `ambush_weight_min` + `["aggressive", "bold"]` trait weights and enqueue ambush followup (`RC4B-P3-06`).
        let held = crate::story_facts::held_trait_ids(ec.npc);
        let agg_w = trait_weight_tags(ec.npc, &["aggressive", "bold"]);
        let w_min = eff
            .get("ambush_weight_min")
            .and_then(DataVal::as_f64)
            .unwrap_or(1.5);
        let ambushes = held
            .iter()
            .any(|t| matches!(t.as_str(), "brave" | "wrathful" | "warlike"))
            || agg_w >= w_min;
        if ambushes {
            req.db.event_store.set_flag(EventFlagRecord {
                id: format!("flag:{}|threat_ambush_{}", req.actor_id, req.npc_id),
                kind: "flag".to_owned(),
                scope_id: req.actor_id.to_string(),
                name: format!("threat_ambush_{}", req.npc_id),
                value: Value::Bool(true),
                expires_season: Some(req.abs_season + 1),
                ..EventFlagRecord::default()
            });
            let ambush_tpl = eff
                .get("ambush_template")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or("threat_ambush");
            let fu_id = format!(
                "{ambush_tpl}_{}_{}_{}",
                req.actor_id, req.npc_id, req.abs_season
            );
            let mut fu_extras = sim_core::OrdMap::new();
            fu_extras.insert("other_id".to_owned(), Value::String(req.npc_id.to_string()));
            fu_extras.insert("situation".to_owned(), Value::String("ambush".to_owned()));
            req.db
                .event_store
                .set_followup(sim_data::EventFollowupRecord {
                    id: fu_id,
                    event_id: ambush_tpl.to_owned(),
                    root_id: req.actor_id.to_string(),
                    scheduled_at: req.abs_season,
                    due_season: req.abs_season,
                    scopes: json!({
                        "root": req.actor_id.to_string(),
                        "other": req.npc_id.to_string(),
                        "npc": req.npc_id.to_string(),
                        "situation": "ambush",
                    }),
                    extras: fu_extras,
                    ..sim_data::EventFollowupRecord::default()
                });
            *ec.result_override = Some("ambush");
        } else {
            *ec.result_override = Some("refuse");
        }
    }
}

pub(super) fn apply_wager_stones(
    req: &mut VerbExecReq<'_>,
    eff: &DataVal,
    ec: &mut EffCtx<'_>,
) -> Option<&'static str> {
    let w_r =
        crate::events::effects_items::lookup_budget(ec.gd, ec.npc.realm_index, "linh_thach_max")
            .max(80.0);
    let share = req
        .interactions
        .knobs
        .get("wager_max_share")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25);
    let a_bal = req
        .db
        .ledger
        .balance(&holder_for(req.db, req.actor_id))
        .max(0.0);
    let n_bal = req
        .db
        .ledger
        .balance(&holder_for(req.db, req.npc_id))
        .max(0.0);
    let parsed = match parse_positive_amount_param(req.param, None) {
        Ok(v) => v,
        Err(e) => return Some(e),
    };
    let cap = a_bal.min(n_bal).min((w_r * share).floor()).max(0.0);
    let stake = parsed
        .or_else(|| eff.get("amount").and_then(DataVal::as_f64))
        .unwrap_or(cap)
        .min(cap);
    if stake <= 0.0 {
        return Some("nothing_to_wager");
    }
    let a_kv = ec
        .actor
        .thien_phu
        .as_ref()
        .and_then(|tp| tp.get("khi_van"))
        .unwrap_or(50.0);
    let n_kv = ec
        .npc
        .thien_phu
        .as_ref()
        .and_then(|tp| tp.get("khi_van"))
        .unwrap_or(50.0);
    // Clamp `wager_stones` `p_win` to `[0.25, 0.75]` (`RC6-04-P1-28`).
    let p_win = (0.5 + (a_kv - n_kv) * 0.004).clamp(0.25, 0.75);
    let wseed = req
        .db
        .world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("seed"))
        .and_then(Value::as_u64)
        .unwrap_or(0);
    let mut wrng = sim_core::GodotPcg32::keyed(
        wseed,
        &format!("wager:{}:{}:{}", req.actor_id, req.npc_id, req.abs_season),
    );
    let won = f64::from(wrng.randf()) < p_win;
    let (from, to) = if won {
        (
            holder_for(req.db, req.npc_id),
            holder_for(req.db, req.actor_id),
        )
    } else {
        (
            holder_for(req.db, req.actor_id),
            holder_for(req.db, req.npc_id),
        )
    };
    let pay = stake.min(req.db.ledger.balance(&from).max(0.0));
    if pay > 0.0
        && let Ok(p) =
            req.db
                .ledger
                .transfer(&from, &to, pay, &MoneyCause::Moved("npc_wager".to_owned()))
    {
        *ec.moved += p;
    }
    // Replace `+att_gain` with `greedy_loss_att` when `won && is_greedy` (`RC6-04-P1-28`).
    let is_greedy = won
        && (trait_weight_min(ec.npc, "greedy") > 1.0
            || crate::story_facts::held_trait_ids(ec.npc)
                .iter()
                .any(|t| t == "greedy"));
    if is_greedy {
        *ec.delta_att += eff
            .get("greedy_loss_att")
            .and_then(DataVal::as_i64)
            .unwrap_or(-3);
    } else {
        *ec.delta_att += eff.get("att_gain").and_then(DataVal::as_i64).unwrap_or(3);
    }
    *ec.result_override = Some(if won { "win" } else { "lose" });
    None
}

fn is_place_closed(pl: &sim_data::PlaceRecord) -> bool {
    matches!(pl.open.as_ref(), Some(Value::Bool(false)))
        || pl.open.as_ref().and_then(Value::as_i64) == Some(0)
}

/// Reveals one unknown open place in `npc`'s current region to `actor_id` (per-player discovery
/// only; never mutates global `pl.hidden`, `RC4B-P2-15`, `RC16-4B-P2-07`).
pub(super) fn reveal_unknown_place_for_actor(
    db: &mut WorldDb,
    actor_id: PersonId,
    actor: &sim_data::PersonRecord,
    npc: &sim_data::PersonRecord,
) -> Option<String> {
    let cur_loc = npc.location_id.as_deref().unwrap_or("");
    let cur_reg = crate::data_cache::parse_place_id_any(cur_loc)
        .and_then(|pl| db.places.get(pl))
        .and_then(|pl| pl.region_id.clone());
    let already: Vec<String> = actor
        .extras
        .get("revealed_places")
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    let eligible = |pl: &sim_data::PlaceRecord| {
        pl.id != cur_loc
            && !is_place_closed(pl)
            && pl.hidden != Some(true)
            && !already.contains(&pl.id)
            && cur_reg
                .as_deref()
                .is_none_or(|r| pl.region_id.as_deref() == Some(r))
    };
    let target = db
        .places
        .iter()
        .find(|(_, pl)| eligible(pl))
        .map(|(_, pl)| pl.id.clone());
    if let Some(ref pl_key) = target {
        if let Some(p) = db.people.get_mut(actor_id) {
            let mut rev = p
                .extras
                .get("revealed_places")
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default();
            if !rev.iter().any(|v| v.as_str() == Some(pl_key.as_str())) {
                rev.push(json!(pl_key));
            }
            p.extras
                .insert("revealed_places".to_owned(), Value::Array(rev));
        }
        db.event_store.set_flag(EventFlagRecord {
            id: format!("flag:{actor_id}|discovered_place_{pl_key}"),
            kind: "flag".to_owned(),
            scope_id: actor_id.to_string(),
            name: format!("discovered_place_{pl_key}"),
            value: Value::Bool(true),
            expires_season: Some(-1),
            ..EventFlagRecord::default()
        });
    }
    target
}

pub(super) fn apply_guide_place(req: &mut VerbExecReq<'_>, ec: &mut EffCtx<'_>) {
    let _ = reveal_unknown_place_for_actor(req.db, req.actor_id, ec.actor, ec.npc);
    *ec.delta_att += 2;
}

pub(super) fn apply_trade_curio_debt(
    req: &mut VerbExecReq<'_>,
    ec: &EffCtx<'_>,
) -> Option<&'static str> {
    let actor_str = req.actor_id.to_string();
    let raw_p = req.param.map(str::trim).unwrap_or("");
    let (confirm_natal, want) = match raw_p.strip_prefix("confirm:") {
        Some(rest) => (true, (!rest.is_empty()).then_some(rest)),
        None => (false, (!raw_p.is_empty()).then_some(raw_p)),
    };
    let picked = req
        .db
        .items_by_owner(&actor_str)
        .iter()
        .copied()
        .find(|&iid| {
            req.db.items.get(iid).is_some_and(|it| {
                want.is_none_or(|w| it.id == w)
                    && !curio_excluded(ec.actor, it)
                    && (confirm_natal || !is_item_natal(ec.actor, &it.id))
                    && effective_item_rarity(it) >= 2
            })
        });
    let Some(iid) = picked else {
        let natal_hit = !confirm_natal
            && req.db.items_by_owner(&actor_str).iter().any(|&i| {
                req.db.items.get(i).is_some_and(|it| {
                    want.is_none_or(|w| it.id == w)
                        && !curio_excluded(ec.actor, it)
                        && is_item_natal(ec.actor, &it.id)
                        && effective_item_rarity(it) >= 2
                })
            });
        return Some(if natal_hit {
            "natal_confirm_required"
        } else {
            "no_curio"
        });
    };
    let npc_str = req.npc_id.to_string();
    let qty = req.db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0);
    if qty > 1.0 + 1e-6 {
        // Allocate and validate ItemId BEFORE mutating source qty (`RC04-P3-02`, `RC504-P0-14`).
        let Some(new_iid) = ItemId::from_u32(req.db.alloc_id("items")) else {
            return Some("item_alloc_failed");
        };
        if let Some(mut unit) = req.db.items.get(iid).cloned() {
            if let Some(it) = req.db.items.get_mut(iid) {
                it.qty = Some(qty - 1.0);
            }
            unit.id = new_iid.to_string();
            unit.owner_id = Some(npc_str);
            unit.qty = Some(1.0);
            req.db.upsert_item(new_iid, unit);
        }
    } else {
        sim_world::economy::outbound::release_outbound_refs(req.db, req.actor_id, iid);
        sim_world::economy::outbound::refund_departed_item_tree(req.db, req.actor_id, iid);
        let _ = req.db.set_item_owner(iid, Some(npc_str));
    }
    enqueue_story_tie_op(
        req.db,
        "debt",
        req.npc_id,
        req.actor_id,
        30,
        req.abs_season,
        "trade_curio",
    );
    None
}
