//! Full 36-verb interaction engine driven by `npc_interactions.json` and `npc_dialogue_lines.json`.

use serde_json::{Value, json};
use sim_core::PersonId;
use sim_data::{DataVal, EventFlagRecord, GameData, NpcDialogueLinesDef, NpcInteractionsDef};
use sim_state::WorldDb;
use sim_world::memories::record_memory;

use crate::interaction::dialogue_voice::{
    BilingualLineInput, npc_attitude_band, select_dialogue_line_bilingual_with_lore,
};
use crate::interaction::reqs::{check_requirements, check_trait_side};
use crate::interaction::service::InteractionOutcome;
use crate::interaction::verb_effects::{EffCtx, apply_interaction_effect};
use crate::interaction::verb_loans::{
    actor_has_any_overdue_loan, has_open_loan_between, has_overdue_loan_between,
};
use crate::interaction::verb_manuals::collect_pair_ties;
use crate::interaction::verb_prevalidate::{PrevalidateInput, prevalidate_effects};

/// Normalizes external verb aliases onto canonical `npc_interactions.json` verb IDs (`36` verbs).
#[must_use]
pub fn canonical_verb_id(raw: &str) -> &str {
    match raw.trim().to_ascii_lowercase().as_str() {
        "talk" | "chat" => "greet",
        "ask_news" => "news",
        "inspect" | "inspect_relation" => "about",
        "sworn" | "propose_sworn_bond" => "brotherhood",
        "propose_dao_lu" => "dao_lu",
        "request_spar" => "spar",
        "ask_work" => "work",
        "call_favour" | "call_in_favour" => "call_favour",
        _ => raw.trim(),
    }
}

/// Request context for executing any of the `36` authored verbs from `npc_interactions.json`.
pub struct VerbExecReq<'a> {
    pub db: &'a mut WorldDb,
    pub interactions: &'a NpcInteractionsDef,
    pub dialogue: &'a NpcDialogueLinesDef,
    pub actor_id: PersonId,
    pub npc_id: PersonId,
    pub verb_id: &'a str,
    pub param: Option<&'a str>,
    pub year: i32,
    pub season: u32,
    pub abs_season: i64,
    pub locale: &'a str,
}

/// Metadata parameters for [`interact_npc_with_gd`].
#[derive(Debug, Clone, Copy)]
pub struct InteractMeta<'a> {
    /// Optional verb parameter (e.g. gift stone amount or note).
    pub param: Option<&'a str>,
    /// Current calendar year.
    pub year: i32,
    /// Current season index (`0..=3`).
    pub season: u32,
    /// Current absolute season (`year * 4 + season`).
    pub abs_season: i64,
    /// Active locale code (`"vi"` or `"en"`).
    pub locale: &'a str,
}

/// Convenience entry point accepting `&GameData` directly.
pub fn interact_npc_with_gd(
    db: &mut WorldDb,
    gd: &GameData,
    actor_id: PersonId,
    npc_id: PersonId,
    verb_id: &str,
    meta: &InteractMeta<'_>,
) -> InteractionOutcome {
    let cached = if gd.npc_dialogue_lines.lines.is_empty() {
        crate::data_cache::get_cached_story_data()
    } else {
        None
    };
    let dialogue = cached
        .as_deref()
        .map_or(&gd.npc_dialogue_lines, |c| &c.npc_dialogue_lines);
    exec_verb_from_data(&mut VerbExecReq {
        db,
        interactions: &gd.npc_interactions,
        dialogue,
        actor_id,
        npc_id,
        verb_id,
        param: meta.param,
        year: meta.year,
        season: meta.season,
        abs_season: meta.abs_season,
        locale: meta.locale,
    })
}

/// Executes any of the `36` verbs defined in `npc_interactions.json` with requirement checks,
/// cooldowns, ledger-safe transfers, tie/flag mutations, and localized dialogue prose.
pub fn exec_verb_from_data(req: &mut VerbExecReq<'_>) -> InteractionOutcome {
    if req.actor_id == req.npc_id {
        return refuse("self_interaction");
    }
    let cid = canonical_verb_id(req.verb_id).to_owned();
    let (actor_snap, npc_snap) = match (
        req.db.people.get(req.actor_id).cloned(),
        req.db.people.get(req.npc_id).cloned(),
    ) {
        (Some(a), Some(n)) => (a, n),
        _ => return refuse("person_not_found"),
    };
    if !actor_snap.alive || !npc_snap.alive {
        return refuse("actor_dead");
    }
    if actor_snap.is_beast || npc_snap.is_beast {
        return refuse("target_is_beast");
    }
    if cid == "call_favour" {
        return crate::interaction::verb_favour::exec_call_favour(req);
    }
    let Some(vdef) = req.interactions.verbs.get_by_key(&cid).cloned() else {
        return refuse("unknown_verb");
    };
    let first_meeting = !npc_snap.met_player.unwrap_or(false);
    let raw_att = crate::events::conditions_custom::attitude_of(&npc_snap);
    // Formula F3 (`npc_traits.gd:1734-1748`, `RC15-4B-P1-10`): initialize `att0` on genuine first meeting
    // only when `attitude == 0 && last_talk_season < 0`.
    let is_player_actor = actor_snap.is_player || req.db.ledger.player_id() == Some(req.actor_id);
    let cur_att = if first_meeting
        && is_player_actor
        && raw_att == 0
        && npc_snap.last_talk_season.unwrap_or(-1) < 0
    {
        crate::interaction::season_tick::compute_first_meeting_att0(
            req.db,
            &npc_snap,
            &actor_snap,
            req.abs_season,
        )
    } else {
        raw_att
    };

    // 1. Strict co-location (exempt remote overdue `repay` per v1 `interaction_service.gd:457-460`).
    let a_loc = actor_snap.location_id.as_deref().unwrap_or("");
    let n_loc = npc_snap.location_id.as_deref().unwrap_or("");
    let remote_overdue_repay =
        cid == "repay" && has_overdue_loan_between(req.db, req.actor_id, req.npc_id);
    if !remote_overdue_repay && (a_loc.is_empty() || n_loc.is_empty() || a_loc != n_loc) {
        return refuse("not_same_place");
    }
    let talk_cnt_key = format!(
        "flag:{}|talk_cnt_{}_{}",
        req.actor_id, req.npc_id, req.abs_season
    );
    if !vdef.bypass_season_limit {
        let cur_cnt = req
            .db
            .event_store
            .get_flag(&talk_cnt_key)
            .and_then(|r| r.value.as_u64())
            .unwrap_or(0);
        if cur_cnt >= 2 {
            return refuse("season_interaction_limit");
        }
    }
    let cd_flag = format!("verb_cd_{}_{cid}", req.npc_id);
    let cd_key = format!("flag:{}|{cd_flag}", req.actor_id);
    if vdef.cooldown > 0
        && let Some(rec) = req.db.event_store.get_flag(&cd_key)
        && rec.expires_season.is_some_and(|exp| exp > req.abs_season)
    {
        return refuse("verb_on_cooldown");
    }
    // Compute Formula F7 trait alignment (`tam_ma_raw`, `cost_mult`) without
    // mutating DB yet (`RC15-4B-P1-13`, `RC16-4B-P2-18`, `interaction_rules.gd:489-509`).
    let f7_used_before = actor_snap
        .heart_demon_used
        .as_ref()
        .and_then(Value::as_f64)
        .unwrap_or(0.0)
        .max(0.0);
    let f7 = eval_f7_trait_alignment(&actor_snap, &vdef.tags, f7_used_before, req.interactions);
    let eff_time = if vdef.time > 0.0 {
        (vdef.time * f7.cost_mult).clamp(0.0, vdef.time)
    } else {
        0.0
    };
    // Enforce pending-event block (`RC15-4B-P2-06`) and F7-scaled `vdef.time` focus-time budget (`RC6-04-P1-23`).
    if vdef.time > 0.0 && crate::events::pulse::has_pending_event_in_world(req.db) {
        return refuse("pending_event_blocks_timed_verb");
    }
    if eff_time > 0.0 && actor_snap.season_time_used.unwrap_or(0.0) + eff_time > 1.0 + 1e-6 {
        return refuse("insufficient_focus_time");
    }

    // 2. Enforce `trait_hook`/`source_trait`/`side` gating on all 19 trait-locked verbs (RC04-P0-07).
    if !check_trait_side(&actor_snap, &npc_snap, &vdef) {
        return refuse("missing_trait");
    }
    // 2b. Check authored requirements (incl. mutual exclusions & pending w_tie_queue ops).
    let bond_ties = collect_pair_ties(req.db, req.actor_id, req.npc_id);
    if let Some(fail_code) = check_requirements(
        req.db,
        &actor_snap,
        &npc_snap,
        cur_att,
        &bond_ties,
        &vdef,
        req.abs_season,
    ) {
        return refuse(fail_code);
    }

    // 3. Acceptance gate mirroring v1 `interaction_rules.gd:184-262`.
    let band = npc_attitude_band(cur_att);
    let raw_sub = req
        .param
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or(if cid == "help" { "loan" } else { "" });
    // Normalize numeric loan amounts and optional `"loan:"` prefix on `help` to `"loan"` (`IC-W17-M2-04`).
    let sub_kind = if raw_sub == "intro" {
        "introduction"
    } else if cid == "help" {
        let stripped = crate::interaction::verb_prevalidate::strip_loan_prefix(raw_sub);
        if stripped.len() != raw_sub.len()
            || raw_sub.eq_ignore_ascii_case("loan")
            || (!matches!(raw_sub, "guide" | "introduction") && stripped.parse::<f64>().is_ok())
        {
            "loan"
        } else {
            raw_sub
        }
    } else {
        raw_sub
    };
    let k_num = |key: &str, d: f64| {
        req.interactions
            .knobs
            .get(key)
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let accept_score = if vdef.always_accept {
        (100.0, false)
    } else {
        let base_bv = if !sub_kind.is_empty() {
            vdef.sub_b_v_map
                .get(sub_kind)
                .copied()
                .unwrap_or(vdef.b_v + vdef.sub_b_v)
        } else {
            vdef.b_v + vdef.sub_b_v
        };
        let mi_luc = actor_snap
            .thien_phu
            .as_ref()
            .and_then(|tp| tp.get("mi_luc"))
            .unwrap_or(50.0);
        let delta_r = (npc_snap.realm_index - actor_snap.realm_index).abs() as f64;
        let sect_standing = npc_snap.parsed_sect_id().map_or(0.0, |sid| {
            let key = sim_world::sects::members::standing_key(sid, req.actor_id);
            req.db.standing.get(&key).map_or(0.0, |r| r.standing)
        });
        let flag_sum: f64 = vdef
            .flag_mods
            .iter()
            .filter_map(|(fk, mv)| {
                let active = if fk == "dao_lu_tie" {
                    bond_ties.iter().any(|t| t == "dao_lu")
                } else if fk == "owes_loan" {
                    // Evaluate loan flags strictly per `(actor_id, npc_id)` pair (`RC6-04-P0-06`).
                    has_open_loan_between(req.db, req.actor_id, req.npc_id)
                } else if fk == "owes_loan_overdue" {
                    has_overdue_loan_between(req.db, req.actor_id, req.npc_id)
                } else {
                    npc_snap
                        .interaction_flags
                        .as_ref()
                        .and_then(|m| m.get(fk))
                        .is_some_and(|v| match v {
                            Value::Bool(b) => *b,
                            Value::Number(n) if fk == "clan_invoked" => {
                                n.as_i64().is_some_and(|exp| exp > req.abs_season)
                            }
                            Value::Object(obj) => {
                                let active_val =
                                    obj.get("value").and_then(Value::as_bool).unwrap_or(true);
                                let not_expired = obj
                                    .get("expires_season")
                                    .and_then(Value::as_i64)
                                    .is_none_or(|exp| exp < 0 || exp > req.abs_season);
                                active_val && not_expired
                            }
                            Value::Null => false,
                            _ => true,
                        })
                        || crate::events::conditions::has_flag_active(
                            req.db,
                            &req.actor_id.to_string(),
                            &format!("{fk}_{}", req.npc_id),
                            req.abs_season,
                        )
                };
                active.then(|| mv.as_f64().unwrap_or(0.0))
            })
            .sum();
        let npc_traits = crate::story_facts::held_trait_ids(&npc_snap);
        let (tr_term, never_pen, is_never) = if !vdef.tags.is_empty() && !npc_traits.is_empty() {
            let mut m = 1.0_f64;
            let mut is_never = false;
            if let Some(cached) = crate::data_cache::get_cached_story_data() {
                for tid in &npc_traits {
                    let Some(tdef) = cached.facts.rules.traits.get_by_key(tid) else {
                        continue;
                    };
                    let Some(tmap) = tdef.tags.as_map() else {
                        continue;
                    };
                    for g in &vdef.tags {
                        if let Some(wv) = tmap.get(g).and_then(DataVal::as_f64) {
                            if wv <= 0.0 {
                                is_never = true;
                                break;
                            }
                            m *= wv;
                        }
                    }
                    if is_never {
                        break;
                    }
                }
            }
            let m_eff = if is_never { 0.1 } else { m.clamp(0.1, 5.0) };
            let tr = sim_core::gmath::roundf(
                k_num("k_tr", 10.0) * (sim_core::gmath::ln(m_eff) / core::f64::consts::LN_2),
            );
            let never = if is_never {
                k_num("never_trait_penalty", -100.0)
            } else {
                0.0
            };
            (tr, never, is_never)
        } else {
            (0.0, 0.0, false)
        };
        let overdue_pen = if actor_has_any_overdue_loan(req.db, req.actor_id)
            && matches!(cid.as_str(), "help" | "loan" | "trade_curio" | "wager")
        {
            -k_num("loan_overdue", 30.0).abs()
        } else {
            0.0
        };
        (
            base_bv
                + k_num("k_att", 1.0) * (cur_att as f64)
                + k_num("k_pr", 0.25) * (mi_luc - 50.0)
                + vdef.g_v * delta_r
                + k_num("k_st", 0.2) * sect_standing
                + tr_term
                + never_pen
                + overdue_pen
                + flag_sum,
            is_never,
        )
    };
    let (accept_score, is_never) = accept_score;
    let accepted = vdef.always_accept || cid == "threaten" || (!is_never && accept_score >= 0.0);
    let mut result_key = if first_meeting && cid == "greet" {
        "first_meeting"
    } else if accepted {
        "accept"
    } else {
        "refuse"
    };

    // 4. Pre-validate mandatory transactional preconditions before mutating state (`RC504-P2-28`).
    let effects = if accepted {
        &vdef.accept_effects
    } else {
        &vdef.refuse_effects
    };
    if let Some(err) = prevalidate_effects(
        req,
        &PrevalidateInput {
            cid: &cid,
            sub_kind,
            accepted,
            band,
            effects,
            actor: &actor_snap,
            npc: &npc_snap,
        },
    ) {
        return refuse(err);
    }
    let f7_raw_tm = f7.tam_ma_raw;

    let mut delta_att = 0_i64;
    let mut moved = 0.0_f64;
    let mut tam_ma_delta = 0.0_f64;
    let mut result_override: Option<&'static str> = None;
    let mut lore_snippet: Option<crate::interaction::verb_lore::LoreSnippet> = None;
    let mut eff_ctx = EffCtx {
        vdef: &vdef,
        actor: &actor_snap,
        npc: &npc_snap,
        cur_att,
        delta_att: &mut delta_att,
        moved: &mut moved,
        tam_ma_delta: &mut tam_ma_delta,
        result_override: &mut result_override,
        lore_snippet: &mut lore_snippet,
    };
    for eff in effects {
        let Some(etype) = eff.get("type").and_then(DataVal::as_str) else {
            continue;
        };
        if *eff_ctx.result_override == Some("nothing_new") && etype == "attitude" {
            continue;
        }
        if accepted && cid == "help" {
            let allow = match sub_kind {
                "guide" => etype == "guide_place",
                "introduction" => etype == "sect_intro",
                _ => etype == "loan_issue",
            };
            if matches!(etype, "loan_issue" | "guide_place" | "sect_intro") && !allow {
                continue;
            }
        }
        if !accepted
            && eff
                .get("when_hostile_only")
                .and_then(DataVal::as_bool)
                .unwrap_or(false)
            && band != "hostile"
        {
            continue;
        }
        if let Some(err) = apply_interaction_effect(req, etype, eff, &mut eff_ctx) {
            return refuse(err);
        }
    }
    if let Some(ro) = result_override {
        result_key = ro;
    }
    let is_nothing_new = result_key == "nothing_new";
    let apply_f7_tm = !is_nothing_new && f7_raw_tm > 0.0;
    if (apply_f7_tm || tam_ma_delta != 0.0)
        && let Some(a) = req.db.people.get_mut(req.actor_id)
    {
        if apply_f7_tm {
            a.tam_ma = (a.tam_ma + f7_raw_tm).max(0.0);
            a.heart_demon_used = Some(json!(f7_used_before + f7_raw_tm));
        }
        if tam_ma_delta != 0.0 {
            a.tam_ma = (a.tam_ma + tam_ma_delta).max(0.0);
        }
    }

    // Guard `greet_cnt` and `greet_gain` on `!first_meeting` (`RC4B-P1-15`).
    if accepted && cid == "greet" {
        if first_meeting {
            delta_att = 0;
        } else {
            let g_key = format!(
                "flag:{}|greet_cnt_{}_{}",
                req.actor_id, req.npc_id, req.year
            );
            let n_greet = req
                .db
                .event_store
                .get_flag(&g_key)
                .and_then(|r| r.value.as_i64())
                .unwrap_or(0);
            let pr = actor_snap
                .thien_phu
                .as_ref()
                .and_then(|tp| tp.get("mi_luc"))
                .unwrap_or(50.0)
                - 50.0;
            let base_g =
                k_num("greet_gain", 2.0) * sim_core::gmath::pow(0.5, n_greet.max(0) as f64);
            delta_att =
                sim_core::gmath::roundf(base_g * (1.0 + k_num("k_ch", 0.01) * pr).max(0.0)) as i64;
            req.db.event_store.set_flag(EventFlagRecord {
                id: g_key,
                kind: "flag".to_owned(),
                scope_id: req.actor_id.to_string(),
                name: format!("greet_cnt_{}_{}", req.npc_id, req.year),
                value: json!(n_greet + 1),
                expires_season: Some((i64::from(req.year) + 1) * 4),
                ..EventFlagRecord::default()
            });
        }
    }
    if is_nothing_new {
        delta_att = 0;
    }
    let att_cap = k_num("attitude_change_max", 10.0).round() as i64;
    if att_cap > 0
        && !matches!(
            cid.as_str(),
            "gift" | "declare_enmity" | "threaten" | "provoke"
        )
        && !(cid == "tempt" && !accepted)
    {
        delta_att = delta_att.clamp(-att_cap, att_cap);
    }

    // Deduct F7-scaled `vdef.time` focus time on timed verbs (`RC6-04-P1-23`, `RC16-4B-P2-18`).
    if !is_nothing_new
        && eff_time > 0.0
        && let Some(actor_mut) = req.db.people.get_mut(req.actor_id)
    {
        let next_time = (actor_mut.season_time_used.unwrap_or(0.0) + eff_time).clamp(0.0, 1.0);
        actor_mut.season_time_used = Some(next_time);
    }

    let new_att = (cur_att + delta_att).clamp(-100, 100);
    if !is_nothing_new && !vdef.bypass_season_limit {
        let next_cnt = req
            .db
            .event_store
            .get_flag(&talk_cnt_key)
            .and_then(|r| r.value.as_u64())
            .unwrap_or(0)
            + 1;
        req.db.event_store.set_flag(EventFlagRecord {
            id: talk_cnt_key,
            kind: "flag".to_owned(),
            scope_id: req.actor_id.to_string(),
            name: format!("talk_cnt_{}_{}", req.npc_id, req.abs_season),
            value: Value::Number(next_cnt.into()),
            expires_season: Some(req.abs_season + 1),
            ..EventFlagRecord::default()
        });
    }
    if let Some(npc_mut) = req.db.people.get_mut(req.npc_id) {
        npc_mut.attitude = Some(Value::Number(new_att.into()));
        npc_mut.last_talk_season = Some(req.abs_season);
        if is_player_actor {
            npc_mut.met_player = Some(true);
        }
    }
    if delta_att != 0 {
        crate::interaction::verb_prevalidate::apply_clan_ripple(
            req.db,
            req.interactions,
            req.actor_id,
            req.npc_id,
            delta_att,
            req.abs_season,
        );
    }
    if !is_nothing_new && vdef.cooldown > 0 {
        req.db.event_store.set_flag(EventFlagRecord {
            id: cd_key,
            kind: "flag".to_owned(),
            scope_id: req.actor_id.to_string(),
            name: cd_flag,
            value: Value::Bool(true),
            expires_season: Some(req.abs_season + i64::from(vdef.cooldown)),
            ..EventFlagRecord::default()
        });
    }

    record_memory(
        req.db,
        req.npc_id,
        json!({
            "yr": req.year,
            "s": req.season,
            "kind": "interaction",
            "verb": cid,
            "result": result_key,
            "other_id": req.actor_id.to_string(),
            "att_delta": delta_att,
        }),
    );

    // Re-read post-mutation NPC & ties so dialogue reflects committed state (`RC04-P2-11`, `RC4B-P1-15`).
    let post_npc = req.db.people.get(req.npc_id).unwrap_or(&npc_snap);
    let post_ties = collect_pair_ties(req.db, req.actor_id, req.npc_id);
    let dlg_att = if cid == "greet" { cur_att } else { new_att };
    let target_cast_key = req
        .param
        .and_then(|raw| raw.trim().parse::<PersonId>().ok())
        .and_then(|pid| req.db.people.get(pid))
        .and_then(|p| p.cast_key.as_deref())
        .unwrap_or("");
    let mut line = select_dialogue_line_bilingual_with_lore(
        &BilingualLineInput {
            db: req.db,
            dl: req.dialogue,
            speaker: post_npc,
            listener_id: Some(req.actor_id),
            listener_name: &actor_snap.name,
            listener_realm: actor_snap.realm_index,
            verb: &cid,
            result: result_key,
            attitude: dlg_att,
            bond_ties: &post_ties,
            target_cast_key,
            param_text: req.param.unwrap_or(""),
            seed_key: &format!("{}:{}:{}:{}", req.year, req.season, req.npc_id, cid),
            locale: req.locale,
        },
        lore_snippet.as_ref(),
    );
    if let Some(snip) = lore_snippet {
        crate::interaction::verb_lore::merge_lore_snippet_into_line(&mut line, &snip, req.locale);
    }

    let final_refused = !accepted || matches!(result_key, "refuse" | "ambush");
    let reason = if final_refused {
        "refused".to_owned()
    } else if is_nothing_new {
        "nothing_new".to_owned()
    } else {
        String::new()
    };
    InteractionOutcome {
        ok: true,
        reason,
        new_attitude: new_att,
        attitude_delta: delta_att,
        stones_moved: moved,
        line: Some(line),
        event_id: None,
    }
}

#[derive(Debug, Clone, Copy)]
struct F7TraitAlignment {
    tam_ma_raw: f64,
    cost_mult: f64,
}

fn eval_f7_trait_alignment(
    actor: &sim_data::PersonRecord,
    tags: &[String],
    f7_used_before: f64,
    interactions: &NpcInteractionsDef,
) -> F7TraitAlignment {
    let neutral = F7TraitAlignment {
        tam_ma_raw: 0.0,
        cost_mult: 1.0,
    };
    if tags.is_empty() {
        return neutral;
    }
    let Some(cached) = crate::data_cache::get_cached_story_data() else {
        return neutral;
    };
    let mut n_with = 0_usize;
    let mut n_against = 0_usize;
    for tid in crate::story_facts::held_trait_ids(actor) {
        let Some(tdef) = cached.facts.rules.traits.get_by_key(&tid) else {
            continue;
        };
        let Some(tmap) = tdef.tags.as_map() else {
            continue;
        };
        let mut p_t = 1.0_f64;
        let mut neg = false;
        for g in tags {
            if let Some(w) = tmap.get(g).and_then(DataVal::as_f64) {
                if w <= 0.0 {
                    neg = true;
                    break;
                }
                p_t *= w;
            }
        }
        if neg || p_t < 0.99 {
            n_against += 1;
        } else if p_t > 1.01 {
            n_with += 1;
        }
    }
    let knob = |k: &str, d: f64| {
        interactions
            .knobs
            .get(&k.to_owned())
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let tam_ma_raw = if n_against > 0 {
        (knob("f7_tm_a", 2.0) * (n_against as f64))
            .min((knob("f7_tm_cap", 6.0) - f7_used_before).max(0.0))
    } else {
        0.0
    };
    let discount = knob("f7_in_char_discount", 0.10).clamp(0.0, 0.95);
    let max_tr = knob("f7_in_char_max_traits", 2.0).max(0.0).round() as usize;
    let exp = n_with.min(max_tr) as i32;
    let cost_mult = if exp > 0 {
        sim_core::gmath::pow(1.0 - discount, f64::from(exp))
    } else {
        1.0
    };
    F7TraitAlignment {
        tam_ma_raw,
        cost_mult,
    }
}

fn refuse(reason: &str) -> InteractionOutcome {
    InteractionOutcome {
        ok: false,
        reason: reason.to_owned(),
        ..InteractionOutcome::default()
    }
}
