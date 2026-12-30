//! Individual effect handlers for the 36 `npc_interactions.json` verbs.

use serde_json::{Value, json};
use sim_core::ItemId;
use sim_data::{DataVal, EventFlagRecord, GameData, InteractionVerbDef, PersonRecord};
use sim_state::MoneyCause;
use sim_world::memories::record_memory;

use crate::data_cache::enqueue_story_tie_op;
use crate::interaction::verb_effects_ext::{
    apply_copy_manual, apply_guide_place, apply_run_threat, apply_trade_curio_debt,
    apply_wager_stones,
};
use crate::interaction::verb_loans::{apply_loan_issue, apply_loan_repay};
use crate::interaction::verb_lore::{
    LoreSnippet, apply_ask_history_lore, apply_describe_person, apply_drink_rumour,
    apply_share_news,
};
pub(super) use crate::interaction::verb_manuals::{collect_pair_ties, teachable_manuals};
use crate::interaction::verb_manuals::{
    curio_excluded, gift_delta_formula_b, holder_for, record_active_buff,
};
use crate::interaction::verbs::VerbExecReq;
use crate::quests::stage_items::is_item_natal;

pub(super) struct EffCtx<'a> {
    pub(super) gd: Option<&'a GameData>,
    pub(super) vdef: &'a InteractionVerbDef,
    pub(super) actor: &'a PersonRecord,
    pub(super) npc: &'a PersonRecord,
    pub(super) cur_att: i64,
    pub(super) delta_att: &'a mut i64,
    pub(super) moved: &'a mut f64,
    pub(super) tam_ma_delta: &'a mut f64,
    pub(super) result_override: &'a mut Option<&'static str>,
    pub(super) lore_snippet: &'a mut Option<LoreSnippet>,
}

/// Resolves an actor's talent tier (`1..=3`) for `talent_id` (`interaction_service.gd:3258-3264`, `RC6-04-P1-28`).
fn talent_tier_of(actor: &PersonRecord, talent_id: &str) -> i64 {
    if let Some(nt) = actor.npc_traits.as_ref() {
        for entry in &nt.talent {
            if entry.id == talent_id {
                return entry.tier.clamp(1, 3);
            }
        }
    }
    for v in &actor.traits {
        if let Some(obj) = v.as_object()
            && obj.get("id").and_then(Value::as_str) == Some(talent_id)
        {
            return obj
                .get("tier")
                .and_then(Value::as_i64)
                .unwrap_or(1)
                .clamp(1, 3);
        }
        if v.as_str() == Some(talent_id) {
            return 1;
        }
    }
    1
}

/// Applies one interaction effect, returning `Some(err_code)` to refuse the whole verb transaction.
pub(super) fn apply_interaction_effect(
    req: &mut VerbExecReq<'_>,
    etype: &str,
    eff: &DataVal,
    ec: &mut EffCtx<'_>,
) -> Option<&'static str> {
    let vdef = ec.vdef;
    let actor = ec.actor;
    let npc = ec.npc;
    let delta_att: &mut i64 = ec.delta_att;
    let moved: &mut f64 = ec.moved;
    let has_explicit_att_eff = vdef
        .accept_effects
        .iter()
        .any(|e| e.get("type").and_then(DataVal::as_str) == Some("attitude"));
    match etype {
        "attitude" => {
            let f = eff.get("formula").and_then(DataVal::as_str).unwrap_or("");
            let actor_traits = crate::story_facts::held_trait_ids(actor);
            let npc_traits = crate::story_facts::held_trait_ids(npc);
            let has_a = |t: &str| actor_traits.iter().any(|x| x == t);
            let has_n = |t: &str| npc_traits.iter().any(|x| x == t);
            let gain = match f {
                "greet" | "gift" => 0,
                "charm" => eff.get("amount").and_then(DataVal::as_i64).unwrap_or(6),
                "charm_tier" => {
                    // `4 + 2 * (comely_tier - 1)` per `npc_interactions.json` & `interaction_service.gd:2145` (`RC6-04-P1-28`).
                    let base = eff.get("base").and_then(DataVal::as_i64).unwrap_or(4);
                    let per_tier = eff.get("per_tier").and_then(DataVal::as_i64).unwrap_or(2);
                    let comely_tier = talent_tier_of(actor, "comely");
                    base + per_tier * (comely_tier - 1).max(0)
                }
                "tempt" => eff.get("amount").and_then(DataVal::as_i64).unwrap_or(4),
                _ => {
                    let is_righteous = npc_traits.iter().any(|t| {
                        matches!(
                            t.as_str(),
                            "temple_raised" | "devout" | "just" | "righteous"
                        )
                    });
                    let is_demonic = has_n("demonic_path");
                    let synergy = match vdef.id.as_str() {
                        "share_tea" => {
                            (has_a("tea_master") && has_n("tea_master"))
                                || has_n("calm")
                                || has_a("calm")
                        }
                        "exchange_poems" => {
                            (has_a("poet") || has_a("scholar_family"))
                                && (has_n("poet") || has_n("scholar_family"))
                        }
                        "play_go" => {
                            has_a("go_player") && (has_n("go_player") || has_n("strategist"))
                        }
                        "drink_with" => {
                            (has_a("drinker") && has_n("drinker")) || has_n("gregarious")
                        }
                        _ => false,
                    };
                    if synergy
                        && let Some(s_amt) = eff.get("synergy_amount").and_then(DataVal::as_i64)
                    {
                        s_amt
                    } else if is_righteous
                        && let Some(r_amt) = eff.get("righteous_amount").and_then(DataVal::as_i64)
                    {
                        r_amt
                    } else if is_demonic
                        && let Some(d_amt) = eff.get("demonic_amount").and_then(DataVal::as_i64)
                    {
                        d_amt
                    } else {
                        eff.get("amount").and_then(DataVal::as_i64).unwrap_or(2)
                    }
                }
            };
            // Presence (`mi_luc`) scaling on positive attitude gains (`interaction_rules.gd:273-276`, `RC15-4B-P2-06`).
            let eff_gain = if gain > 0 && f != "greet" && f != "gift" {
                let mi_luc = actor
                    .thien_phu
                    .as_ref()
                    .and_then(|tp| tp.get("mi_luc"))
                    .unwrap_or(50.0);
                let k_ch = req
                    .interactions
                    .knobs
                    .get("k_ch")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.01);
                let mult = (1.0 + k_ch * (mi_luc - 50.0)).max(0.0);
                ((gain as f64) * mult + 0.5).floor() as i64
            } else {
                gain
            };
            *delta_att += eff_gain;
            // Oracle `interaction_service.gd:2150-2165` (`RC15-4B-P3-07`): `tempt` accept queues `soft` `"friend"` `+15`.
            if vdef.id == "tempt" && gain > 0 {
                enqueue_story_tie_op(
                    req.db,
                    "soft_friend",
                    req.npc_id,
                    req.actor_id,
                    15,
                    req.abs_season,
                    "tempt",
                );
            }
            // Drive `soften_enmity` (`exhort`, `RC4B-P1-11`) & `friendly_soft_friend` (`exchange_poems`).
            if let Some(soften) = eff
                .get("soften_enmity")
                .and_then(DataVal::as_i64)
                .filter(|&v| v > 0)
            {
                let cfg = sim_world::ties::TiesConfig::default();
                sim_world::ties::write_soft(
                    &cfg,
                    req.db,
                    &sim_world::ties::SoftWrite {
                        holder: req.npc_id,
                        other: req.actor_id,
                        kind: "enmity".to_owned(),
                        delta_units: -soften,
                        season: req.abs_season,
                        outside_cap: false,
                        deed: false,
                        floor: false,
                        cause: json!({ "kind": vdef.id }),
                    },
                );
            }
            if let Some(fsf) = eff
                .get("friendly_soft_friend")
                .and_then(DataVal::as_i64)
                .filter(|&v| v > 0)
            {
                let post_att = (ec.cur_att + *delta_att).clamp(-100, 100);
                let post_band = crate::interaction::dialogue_voice::npc_attitude_band(post_att);
                if matches!(
                    sim_rules::interaction_rules::try_band_rank(post_band),
                    Some(r) if r >= 4
                ) {
                    enqueue_story_tie_op(
                        req.db,
                        "soft_friend",
                        req.npc_id,
                        req.actor_id,
                        fsf,
                        req.abs_season,
                        &vdef.id,
                    );
                }
            }
        }
        "give_gift" => {
            let g_key = format!("flag:{}|gift_cnt_{}_{}", req.actor_id, req.npc_id, req.year);
            let n_gift = req
                .db
                .event_store
                .get_flag(&g_key)
                .and_then(|r| r.value.as_i64())
                .unwrap_or(0);
            let raw_p = req.param.map(str::trim).unwrap_or("");
            let gift_val = if let Ok(iid) = raw_p.parse::<ItemId>()
                && let Some(it) = req.db.items.get(iid).cloned()
                && it.owner_id.as_deref() == Some(actor.id.as_str())
            {
                if curio_excluded(actor, &it) || is_item_natal(actor, &it.id) {
                    return Some("item_protected");
                }
                let v = it.value.unwrap_or(0.0).max(0.0);
                let qty = it.qty.unwrap_or(1.0);
                if qty > 1.0 + 1e-6 {
                    let Some(new_iid) = ItemId::from_u32(req.db.alloc_id("items")) else {
                        return Some("item_alloc_failed");
                    };
                    if let Some(src) = req.db.items.get_mut(iid) {
                        src.qty = Some(qty - 1.0);
                    }
                    let mut unit = it;
                    unit.id = new_iid.to_string();
                    unit.owner_id = Some(req.npc_id.to_string());
                    unit.qty = Some(1.0);
                    req.db.upsert_item(new_iid, unit);
                } else {
                    sim_world::economy::outbound::release_outbound_refs(req.db, req.actor_id, iid);
                    sim_world::economy::outbound::refund_departed_item_tree(
                        req.db,
                        req.actor_id,
                        iid,
                    );
                    let _ = req.db.set_item_owner(iid, Some(req.npc_id.to_string()));
                }
                v
            } else {
                let amt = if raw_p.is_empty() {
                    10.0
                } else {
                    raw_p.parse::<f64>().unwrap_or(-1.0)
                };
                if !amt.is_finite() || amt <= 0.0 {
                    return Some("invalid_amount");
                }
                let from = holder_for(req.db, req.actor_id);
                let to = holder_for(req.db, req.npc_id);
                if req.db.ledger.balance(&from) + 1e-9 < amt {
                    return Some("insufficient_stones");
                }
                let Ok(paid) = req.db.ledger.transfer(
                    &from,
                    &to,
                    amt,
                    &MoneyCause::Moved("npc_gift".to_owned()),
                ) else {
                    return Some("transfer_failed");
                };
                *moved += paid;
                paid
            };
            *delta_att += gift_delta_formula_b(req, npc, actor, gift_val, n_gift);
            req.db.event_store.set_flag(EventFlagRecord {
                id: g_key,
                kind: "flag".to_owned(),
                scope_id: req.actor_id.to_string(),
                name: format!("gift_cnt_{}_{}", req.npc_id, req.year),
                value: Value::Number((n_gift + 1).into()),
                expires_season: Some((i64::from(req.year) + 1) * 4),
                ..EventFlagRecord::default()
            });
        }
        "form_bond" => {
            let bond = eff
                .get("bond")
                .and_then(DataVal::as_str)
                .unwrap_or("companion");
            let ties = collect_pair_ties(req.db, req.actor_id, req.npc_id);
            let is_kin = {
                let a_kids: Vec<String> =
                    sim_world::ties::families::children_of(req.db, req.actor_id)
                        .into_iter()
                        .map(|k| k.to_string())
                        .collect();
                let b_kids: Vec<String> =
                    sim_world::ties::families::children_of(req.db, req.npc_id)
                        .into_iter()
                        .map(|k| k.to_string())
                        .collect();
                sim_rules::interaction_rules::shares_kin_relation(
                    &actor.id,
                    actor,
                    &npc.id,
                    npc,
                    ties.iter().any(|t| t == "kin"),
                    &a_kids,
                    &b_kids,
                )
            };
            let is_sd = {
                let am = crate::cast_life::marriages::master_id_of(req.db, req.actor_id);
                let bm = crate::cast_life::marriages::master_id_of(req.db, req.npc_id);
                sim_rules::interaction_rules::shares_su_do_relation(
                    &actor.id,
                    actor,
                    &npc.id,
                    npc,
                    ties.iter().any(|t| t == "su_do"),
                    am.as_deref(),
                    bm.as_deref(),
                )
            };
            let is_kn = ties.iter().any(|t| t == "ket_nghia");
            let is_dl = ties.iter().any(|t| t == "dao_lu")
                || actor.spouse_id.as_deref() == Some(npc.id.as_str())
                || npc.spouse_id.as_deref() == Some(actor.id.as_str());
            match bond {
                "dao_lu" => {
                    if !crate::events::materialize::can_pair_dao_lu_db(req.db, actor, npc)
                        || is_kn
                        || is_kin
                        || is_sd
                    {
                        return Some("dao_lu_ineligible");
                    }
                }
                "brotherhood" | "ket_nghia" => {
                    if is_dl || is_kin || is_sd {
                        return Some("bond_exclusion");
                    }
                }
                "disciple" | "su_do" if is_dl || is_kin || is_kn => {
                    return Some("bond_exclusion");
                }
                _ => {}
            }
            if matches!(bond, "su_do" | "disciple") {
                // Route synchronously through canonical `Ties::set_master` (`RC-W2C-03`).
                if !sim_world::ties::Ties::set_master(
                    req.db,
                    req.npc_id,
                    Some(req.actor_id),
                    req.abs_season,
                ) {
                    return Some("bond_exclusion");
                }
            } else {
                let raw_op = match bond {
                    "dao_lu" => "pin_dao_lu",
                    "brotherhood" | "ket_nghia" => "pin_ket_nghia",
                    "companion" => "pin_companion",
                    _ => "soft_friend",
                };
                enqueue_story_tie_op(
                    req.db,
                    raw_op,
                    req.actor_id,
                    req.npc_id,
                    15,
                    req.abs_season,
                    "interaction_bond",
                );
                if bond == "dao_lu" {
                    let (a_s, n_s) = (req.actor_id.to_string(), req.npc_id.to_string());
                    if let Some(a) = req.db.people.get_mut(req.actor_id) {
                        a.spouse_id = Some(n_s);
                        a.marital_status = Some("married".to_owned());
                    }
                    if let Some(n) = req.db.people.get_mut(req.npc_id) {
                        n.spouse_id = Some(a_s);
                        n.marital_status = Some("married".to_owned());
                    }
                    req.db.mark_hook_dirty(req.actor_id);
                    req.db.mark_hook_dirty(req.npc_id);
                }
            }
            if !has_explicit_att_eff {
                *delta_att += 8;
            }
        }
        "declare_enmity" => {
            let strength = eff.get("strength").and_then(DataVal::as_i64).unwrap_or(30);
            enqueue_story_tie_op(
                req.db,
                "soft_enmity",
                req.actor_id,
                req.npc_id,
                strength,
                req.abs_season,
                "interaction_enmity",
            );
            enqueue_story_tie_op(
                req.db,
                "soft_enmity",
                req.npc_id,
                req.actor_id,
                strength,
                req.abs_season,
                "interaction_enmity",
            );
        }
        "tam_ma" => {
            let base = eff.get("amount").and_then(DataVal::as_f64).unwrap_or(-2.0);
            let delta_r = npc.realm_index - actor.realm_index;
            let amt = if let Some(per_above) = eff.get("per_realm_above").and_then(DataVal::as_f64)
            {
                base + per_above * (delta_r.max(0) as f64)
            } else if delta_r > 0
                && let Some(sen_amt) = eff.get("senior_amount").and_then(DataVal::as_f64)
            {
                sen_amt
            } else {
                base
            };
            *ec.tam_ma_delta += amt;
        }
        "grant_insight" => {
            let lesson = req.param.unwrap_or("insight").trim();
            if lesson.starts_with("manual:") {
                return None;
            }
            let cd_id = format!("flag:{}|teach_yr_{}_{}", req.actor_id, req.npc_id, req.year);
            if req.db.event_store.get_flag(&cd_id).is_some_and(|r| {
                r.expires_season
                    .is_none_or(|exp| exp < 0 || exp > req.abs_season)
            }) {
                return Some("teach_yearly_limit");
            }
            let ins_base = req
                .interactions
                .knobs
                .get("ins_base")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.10);
            let gap = (npc.realm_index - actor.realm_index).max(0) as f64;
            let pct = 100.0 * ins_base * (1.0 + gap);
            req.db.event_store.set_flag(EventFlagRecord {
                id: cd_id,
                kind: "flag".to_owned(),
                scope_id: req.actor_id.to_string(),
                name: format!("teach_yr_{}_{}", req.npc_id, req.year),
                value: Value::Bool(true),
                expires_season: Some(req.abs_season + 4),
                ..EventFlagRecord::default()
            });
            record_active_buff(
                req.db,
                req.actor_id,
                "teach",
                "cultivation_speed_pct",
                pct,
                req.abs_season + 2,
            );
        }
        "copy_manual" => return apply_copy_manual(req, ec),
        "run_spar" => {
            *delta_att += eff
                .get("default_att")
                .and_then(DataVal::as_i64)
                .unwrap_or(2);
            req.db.event_store.set_flag(EventFlagRecord {
                id: format!("flag:{}|pending_spar_{}", req.actor_id, req.npc_id),
                kind: "flag".to_owned(),
                scope_id: req.actor_id.to_string(),
                name: format!("pending_spar_{}", req.npc_id),
                value: Value::Bool(true),
                expires_season: Some(req.abs_season + 1),
                ..EventFlagRecord::default()
            });
        }
        "run_threat" => apply_run_threat(req, eff, ec),
        "wager_stones" => return apply_wager_stones(req, eff, ec),
        "set_flag" => {
            if let Some(f) = eff.get("flag").and_then(DataVal::as_str) {
                // Default omitted TTL to `-1` (permanent) so deed flags never expire after 8 seasons (`RC6-04-P1-26`).
                let ttl = eff
                    .get("ttl_seasons")
                    .or_else(|| eff.get("expires_seasons"))
                    .or_else(|| eff.get("duration_seasons"))
                    .and_then(DataVal::as_i64)
                    .unwrap_or(-1);
                let scope = eff
                    .get("scope")
                    .and_then(DataVal::as_str)
                    .unwrap_or(&req.actor_id.to_string())
                    .to_owned();
                let exp = if ttl >= 0 { req.abs_season + ttl } else { -1 };
                req.db.event_store.set_flag(EventFlagRecord {
                    id: format!("flag:{scope}|{f}_{}", req.npc_id),
                    kind: "flag".to_owned(),
                    scope_id: scope,
                    name: format!("{f}_{}", req.npc_id),
                    value: Value::Bool(true),
                    expires_season: Some(exp),
                    ..EventFlagRecord::default()
                });
                if let Some(nmut) = req.db.people.get_mut(req.npc_id) {
                    let mut flags = nmut
                        .interaction_flags
                        .as_ref()
                        .and_then(Value::as_object)
                        .cloned()
                        .unwrap_or_default();
                    flags.insert(
                        f.to_owned(),
                        if f == "clan_invoked" {
                            serde_json::json!(exp)
                        } else if ttl >= 0 {
                            serde_json::json!({ "value": true, "expires_season": exp })
                        } else {
                            Value::Bool(true)
                        },
                    );
                    nmut.interaction_flags = Some(Value::Object(flags));
                }
            }
        }
        "log_deed" => {
            let kind = eff
                .get("kind")
                .and_then(DataVal::as_str)
                .unwrap_or(&vdef.id);
            record_memory(
                req.db,
                req.actor_id,
                json!({ "yr": req.year, "s": req.season, "kind": kind, "other_id": req.npc_id.to_string() }),
            );
        }
        "grant_season_buff" => {
            let stat = eff
                .get("stat")
                .or_else(|| eff.get("buff"))
                .and_then(DataVal::as_str)
                .unwrap_or("cultivation_speed_pct");
            let ties = collect_pair_ties(req.db, req.actor_id, req.npc_id);
            let are_spouses = actor.spouse_id.as_deref() == Some(npc.id.as_str())
                || npc.spouse_id.as_deref() == Some(actor.id.as_str())
                || ties.iter().any(|t| t == "dao_lu");
            let is_dc = vdef.id == "propose_dual_cultivation";
            let npc_is_dual = crate::story_facts::held_trait_ids(npc)
                .iter()
                .any(|t| t == "dual_cultivator");
            let val = if is_dc && (are_spouses || npc_is_dual) {
                eff.get("synergy_value")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(20.0)
            } else {
                eff.get("value")
                    .or_else(|| eff.get("synergy_value"))
                    .and_then(DataVal::as_f64)
                    .unwrap_or(if is_dc { 15.0 } else { 5.0 })
            };
            let dur = eff
                .get("seasons")
                .and_then(DataVal::as_i64)
                .unwrap_or(2)
                .max(1);
            record_active_buff(
                req.db,
                req.actor_id,
                &vdef.id,
                stat,
                val,
                req.abs_season + dur,
            );
            if is_dc
                && !are_spouses
                && let Some(psid) = actor.parsed_sect_id()
                && req
                    .db
                    .sects
                    .get(psid)
                    .and_then(|s| s.alignment.as_deref())
                    .is_some_and(|a| a.trim().eq_ignore_ascii_case("chinh"))
            {
                let pen = req
                    .interactions
                    .knobs
                    .get("dual_cultivation_scandal_standing")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(-8.0);
                if pen != 0.0 {
                    let _ = sim_world::sects::members::change_standing(
                        req.db,
                        psid,
                        req.actor_id,
                        pen,
                        0.0,
                    );
                }
            }
        }
        "share_news" => apply_share_news(req, eff, ec),
        "drink_rumour" => apply_drink_rumour(req, eff, ec),
        "describe_person" => apply_describe_person(req, ec),
        "ask_history_lore" => apply_ask_history_lore(req, eff, ec),
        "guide_place" => apply_guide_place(req, ec),
        "sect_intro" => {
            if !crate::interaction::verb_prevalidate::has_valid_sect_intro(req.db, actor, npc) {
                return Some("invalid_introduction");
            }
            *delta_att += 4;
            if let Some(sid) = npc.parsed_sect_id() {
                let _ =
                    sim_world::sects::members::change_standing(req.db, sid, req.actor_id, 5.0, 0.0);
            }
        }
        "clan_invoke_bonus" => {
            // Read `"duration_seasons"` (fallback `"seasons"`, default `4`) (`RC6-04-P1-26`).
            let dur = eff
                .get("duration_seasons")
                .or_else(|| eff.get("seasons"))
                .and_then(DataVal::as_i64)
                .unwrap_or(4)
                .max(1);
            if let Some(nmut) = req.db.people.get_mut(req.npc_id) {
                let mut flags = nmut
                    .interaction_flags
                    .as_ref()
                    .and_then(Value::as_object)
                    .cloned()
                    .unwrap_or_default();
                flags.insert(
                    "clan_invoked".to_owned(),
                    serde_json::json!(req.abs_season + dur),
                );
                nmut.interaction_flags = Some(Value::Object(flags));
            }
        }
        "haggle_flag" => {
            if let Some(nmut) = req.db.people.get_mut(req.npc_id) {
                let mut flags = nmut
                    .interaction_flags
                    .as_ref()
                    .and_then(Value::as_object)
                    .cloned()
                    .unwrap_or_default();
                flags.insert(
                    "haggled_season".to_owned(),
                    serde_json::json!(req.abs_season),
                );
                nmut.interaction_flags = Some(Value::Object(flags));
            }
        }
        "trade_curio_debt" => return apply_trade_curio_debt(req, ec),
        "loan_issue" => return apply_loan_issue(req, ec.gd, eff, etype, moved),
        "loan_repay" => return apply_loan_repay(req, ec.gd, delta_att, moved),
        "ask_work" => {
            // Delegate to shared `quests::service_offers::ask_work_with_templates` enforcing cap,
            // `offers_per_season`, hostility, and sect-aware `source` (`RC6-04-P1-37`).
            let wseed = req
                .db
                .world
                .w_meta
                .as_ref()
                .and_then(|m| m.get("seed"))
                .and_then(Value::as_u64)
                .unwrap_or(0);
            let offered = crate::data_cache::get_cached_story_data().and_then(|cached| {
                crate::quests::service_offers::ask_work_with_templates(
                    req.db,
                    &cached.quest_templates,
                    req.actor_id,
                    req.npc_id,
                    wseed,
                    req.abs_season,
                )
            });
            if offered.is_none() {
                *ec.result_override = Some("no_work");
            }
        }
        "open_trade" => {
            let haggled = req.db.people.get(req.npc_id).is_some_and(|n| {
                crate::interaction::dialogue_voice::is_npc_haggled_this_season(n, req.abs_season)
            });
            let band = crate::interaction::dialogue_voice::npc_attitude_band(ec.cur_att);
            req.db.event_store.set_flag(EventFlagRecord {
                id: format!("flag:{}|open_trade_{}", req.actor_id, req.npc_id),
                kind: "flag".to_owned(),
                scope_id: req.actor_id.to_string(),
                name: format!("open_trade_{}", req.npc_id),
                value: serde_json::json!({
                    "haggled": haggled,
                    "band": band,
                    "barter_ready": true,
                    "zero_slot_burn": true,
                    "npc_id": req.npc_id.to_string(),
                }),
                expires_season: Some(req.abs_season + 1),
                ..EventFlagRecord::default()
            });
        }
        "open_provoke" => {
            let npc_sect = npc.sect_id.as_deref().unwrap_or("");
            let actor_place_sect = ec
                .actor
                .location_id
                .as_deref()
                .and_then(crate::data_cache::parse_place_id_any)
                .and_then(|pl_id| req.db.places.get(pl_id))
                .and_then(|pl| pl.sect_id.as_deref())
                .unwrap_or("");
            if !npc_sect.is_empty()
                && actor_place_sect == npc_sect
                && let Some(sid) = npc.parsed_sect_id()
            {
                let stand_delta = eff
                    .get("sect_seat_standing")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(-10.0);
                let _ = sim_world::sects::members::change_standing(
                    req.db,
                    sid,
                    req.actor_id,
                    stand_delta,
                    0.0,
                );
            }
            let tpl = eff
                .get("template")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or("provoke_duel");
            req.db.event_store.set_flag(EventFlagRecord {
                id: format!("flag:{}|open_provoke_{}", req.actor_id, req.npc_id),
                kind: "flag".to_owned(),
                scope_id: req.actor_id.to_string(),
                name: format!("open_provoke_{}", req.npc_id),
                value: serde_json::json!({
                    "template": tpl,
                    "situation": "foreseen",
                    "mercy_choice": true,
                    "npc_id": req.npc_id.to_string(),
                }),
                expires_season: Some(req.abs_season + 1),
                ..EventFlagRecord::default()
            });
        }
        _ => {}
    }
    None
}
