//! Template conversion, Formula C deadlines, and unspent-fact candidate helpers
//! extracted from `quests::generator` to keep every file well under 780 LOC.

use serde_json::Value;
use sim_core::{PersonId, SectId};
use sim_data::{DataVal, QuestRecord, QuestTemplateDef};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};

use crate::quests::generator::{QuestOfferParams, QuestStageMeta, QuestTemplate};
use crate::quests::rewards::rule_f64;
use crate::quests::service_outcomes::QuestOutcomeEntry;

pub(super) fn human_stage_objective(kind: &str) -> &'static str {
    match kind {
        "visit" => "Travel to the designated location or contact.",
        "deliver" => "Deliver the requested item or spirit stones.",
        "defeat" => "Defeat the marked adversary.",
        "craft" => "Craft the requested item.",
        "mission" => "Complete the assigned field or remote mission.",
        "reach" => "Reach the required cultivation level.",
        "event" => "Resolve the linked encounter.",
        _ => "Complete the commission objective.",
    }
}

/// Returns the authored draw share for `tier` from `quest_rules.json["tiers"][tier]["share"]`,
/// defaulting to the rebalanced `T-063` weights (`errand: 0.25, ordinary: 0.40, major: 0.27, legendary: 0.08`).
pub(super) fn tier_draw_share(tier: &str) -> f64 {
    let default = match tier {
        "errand" => 0.25,
        "ordinary" => 0.40,
        "major" => 0.27,
        "legendary" => 0.08,
        _ => 0.25,
    };
    crate::data_cache::get_cached_story_data()
        .and_then(|c| {
            c.quest_rules
                .config
                .get("tiers")
                .and_then(DataVal::as_map)
                .and_then(|m| m.get(tier))
                .and_then(DataVal::as_map)
                .and_then(|t| t.get("share"))
                .and_then(DataVal::as_f64)
        })
        .filter(|v| v.is_finite() && *v > 0.0)
        .unwrap_or(default)
}

/// Returns the minimum realm index eligible for `"legendary"` quests (`quest_rules.json`: `"ket_dan"` -> `2`).
pub(super) fn legendary_min_realm_index() -> i64 {
    let slug = crate::data_cache::get_cached_story_data()
        .and_then(|c| {
            c.quest_rules
                .config
                .get("legendary_min_realm")
                .and_then(DataVal::as_str)
                .map(str::to_owned)
        })
        .unwrap_or_else(|| "ket_dan".to_owned());
    match slug.as_str() {
        "luyen_khi" => 0,
        "truc_co" => 1,
        "ket_dan" => 2,
        "nguyen_anh" => 3,
        "hoa_than" => 4,
        _ => 2,
    }
}

/// Returns Formula C `w_i` for a single stage (`quest_rules.gd:142-151`, `RC4B-P2-03`).
pub(super) fn stage_window_seasons(stage: &QuestStageMeta) -> i64 {
    if let Some(w) = stage.window
        && w > 0
    {
        return w;
    }
    if stage.kind == "mission" {
        return i64::from(stage.seasons).max(1);
    }
    stage_window_default(&stage.kind)
}

fn stage_window_default(kind: &str) -> i64 {
    if let Some(cached) = crate::data_cache::get_cached_story_data()
        && let Some(w) = cached
            .quest_rules
            .config
            .get("stage_window_default")
            .and_then(DataVal::as_map)
            .and_then(|m| m.get(kind))
            .and_then(DataVal::as_i64)
        && w > 0
    {
        return w;
    }
    match kind {
        "event" | "visit" | "deliver" | "defeat" => 2,
        "craft" => 3,
        "mission" => 1,
        "reach" => 6,
        _ => 1,
    }
}

/// Returns Formula C `deadline_max` per tier (`errand: 12, ordinary: 20, major: 32, legendary: 40`).
pub(super) fn tier_deadline_max(tier: &str) -> i64 {
    let def = match tier {
        "errand" => 12,
        "ordinary" => 20,
        "major" => 32,
        "legendary" => 40,
        _ => 20,
    };
    crate::data_cache::get_cached_story_data()
        .and_then(|c| {
            c.quest_rules
                .config
                .get("tiers")
                .and_then(DataVal::as_map)
                .and_then(|m| m.get(tier))
                .and_then(DataVal::as_map)
                .and_then(|t| t.get("deadline_max"))
                .and_then(DataVal::as_i64)
        })
        .filter(|&v| v > 0)
        .unwrap_or(def)
}

/// Formula C deadline span: `min(ceil((travel + sum(stage_window)) * (1 + slack)), deadline_max)`
/// (`quest_rules.gd:195-207`, `RC4B-P2-03`).
#[must_use]
pub(crate) fn compute_formula_c_deadline(
    tier: &str,
    stages: &[QuestStageMeta],
    stage_kinds: &[String],
    travel_seasons: i64,
) -> i64 {
    let stage_sum: i64 = if !stages.is_empty() {
        stages.iter().map(stage_window_seasons).sum()
    } else if !stage_kinds.is_empty() {
        stage_kinds.iter().map(|k| stage_window_default(k)).sum()
    } else {
        2
    };
    let w_sum = (travel_seasons.max(0) + stage_sum).max(1);
    let slack = rule_f64("slack", 0.50).max(0.0);
    let dl_max = tier_deadline_max(tier);
    let raw_dl = ((w_sum as f64) * (1.0 + slack) - 1e-9).ceil() as i64;
    raw_dl.min(dl_max).max(1)
}

/// Returns `true` when `tpl` contains a `"reach"` stage without explicit threshold fields (`RC4B-P3-04`).
pub(super) fn has_unannotated_reach_stage(tpl: &QuestTemplate) -> bool {
    tpl.stages.iter().any(|s| {
        s.kind == "reach"
            && s.target_level == 0
            && s.target_realm.is_none()
            && s.target_stage <= 0
            && s.target_stat.is_empty()
    })
}

/// Returns the living player's stage when they are at `realm_index >= 4`, else `0`.
pub(super) fn player_stage_at_max_realm(db: &WorldDb) -> i64 {
    db.people
        .iter()
        .map(|(_, p)| p)
        .find(|p| p.is_player && p.alive && p.realm_index >= 4)
        .map_or(0, |p| p.stage)
}

pub(super) fn convert_template(t: &QuestTemplateDef) -> QuestTemplate {
    let tier = if t.tier.is_empty() {
        "ordinary"
    } else {
        t.tier.as_str()
    };
    let (base_stones, base_tu_vi) = match tier {
        "errand" => (45.0, 10.0),
        "ordinary" => (95.0, 22.0),
        "major" => (240.0, 55.0),
        "legendary" => (650.0, 140.0),
        _ => (75.0, 16.0),
    };
    let stages: Vec<QuestStageMeta> = t
        .stages
        .iter()
        .map(|s| QuestStageMeta {
            kind: s.kind.clone(),
            title: if !s.title.trim().is_empty() {
                s.title.clone()
            } else if !s.text.trim().is_empty() {
                s.text.clone()
            } else {
                human_stage_objective(&s.kind).to_owned()
            },
            text: s.text.clone(),
            item_class: s.item_class.clone(),
            quality_min: s.quality_min.unwrap_or(0),
            target_level: s.target_level.unwrap_or(0),
            target_realm: s.extra.get("target_realm").and_then(DataVal::as_i64),
            target_stage: s
                .extra
                .get("target_stage")
                .and_then(DataVal::as_i64)
                .unwrap_or(0),
            target_stat: s
                .extra
                .get("target_stat")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned(),
            target_value: s
                .extra
                .get("target_value")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0),
            event_id: s
                .extra
                .get("event_id")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned(),
            event_tag: s
                .extra
                .get("event_tag")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned(),
            place_slot: s.place_slot.clone(),
            target_slot: s.target_slot.clone(),
            presence: s
                .extra
                .get("presence")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned(),
            seasons: u32::try_from(s.seasons.unwrap_or(1).max(1)).unwrap_or(1),
            use_mission_param: s
                .extra
                .get("use_mission_param")
                .and_then(DataVal::as_bool)
                .unwrap_or(false),
            window: s.window.map(i64::from),
            place_id: String::new(),
            target_id: String::new(),
            deliver_share: s.deliver_share,
            deliver_price: None,
            if_target_lost: s
                .extra
                .get("if_target_lost")
                .and_then(DataVal::as_str)
                .filter(|v| !v.is_empty())
                .unwrap_or("orphan")
                .to_owned(),
            rewards: Vec::new(),
        })
        .collect();
    let stage_kinds: Vec<String> = stages.iter().map(|s| s.kind.clone()).collect();
    let deadline = compute_formula_c_deadline(tier, &stages, &stage_kinds, 0);
    let objective = stages
        .first()
        .map(|s| s.title.clone())
        .filter(|s| !s.trim().is_empty())
        .or_else(|| (!t.stake_text.trim().is_empty()).then(|| t.stake_text.clone()))
        .or_else(|| {
            t.offer_text
                .first()
                .filter(|s| !s.trim().is_empty())
                .cloned()
        })
        .unwrap_or_else(|| human_stage_objective("").to_owned());
    // Exclude adversary_sect standing penalties from the player's completion standing reward (`RC6-04-P1-18`).
    let reward_standing = t
        .outcomes
        .iter()
        .filter(|o| {
            o.on == "completed"
                && o.effect == "standing"
                && (o.role.is_empty() || matches!(o.role.as_str(), "player" | "offerer_sect"))
        })
        .filter_map(|o| o.amount)
        .sum();
    let reward_wealth_share = t
        .outcomes
        .iter()
        .filter(|o| o.on == "completed" && o.effect == "wealth")
        .filter_map(|o| o.amount_share)
        .sum();
    let outcomes: Vec<QuestOutcomeEntry> = t
        .outcomes
        .iter()
        .map(|o| QuestOutcomeEntry {
            on: o.on.clone(),
            role: o.role.clone(),
            effect: o.effect.clone(),
            amount: o.amount,
            amount_share: o.amount_share,
            resolved_amount: None,
        })
        .collect();
    let rare_reward = t
        .rare_reward
        .as_ref()
        .map(crate::quests::rewards::data_val_to_json)
        .filter(|v| !v.is_null());
    QuestTemplate {
        id: t.id.clone(),
        kind: tier.to_owned(),
        title: if t.name.is_empty() {
            t.id.clone()
        } else {
            t.name.clone()
        },
        realm_min: i64::from(t.realm_min),
        realm_max: i64::from(t.realm_max.max(t.realm_min)),
        weight: f64::from(t.weight).max(0.1),
        offer_kinds: t.offer_kinds.clone(),
        fact_kinds: t.fact_kinds.clone(),
        place_kinds: t.place_kinds.clone(),
        requires_sect_war: t.requires_sect_war,
        stake_text: t.stake_text.clone(),
        offer_text: t.offer_text.clone(),
        objective,
        base_reward_stones: base_stones,
        base_reward_tu_vi: base_tu_vi,
        deadline_seasons: deadline,
        total_stages: (stages.len() as u32).max(1),
        stage_kinds,
        stages,
        reward_standing,
        reward_wealth_share,
        has_rare_reward: rare_reward.is_some(),
        rare_reward,
        outcomes,
        cash_share_range: crate::quests::generator_slots::parse_cash_share_range(&t.params),
        mission_seasons_range: crate::quests::generator_slots::parse_mission_seasons_range(
            &t.params,
        ),
        slots: crate::quests::generator_slots::convert_slot_defs(&t.slots),
    }
}

pub(super) fn is_pair_spent(spent_pairs: &[String], tpl_id: &str, fact_id: &str) -> bool {
    !fact_id.is_empty()
        && spent_pairs
            .iter()
            .any(|sp| sp == &format!("{tpl_id}|{fact_id}"))
}

pub(super) fn tpl_needs_non_offerer_target(tpl: &QuestTemplate) -> bool {
    tpl.kind == "bounty"
        || tpl.stage_kinds.iter().any(|s| s == "defeat")
        || tpl
            .stages
            .iter()
            .any(|s| !s.target_slot.is_empty() && s.target_slot != "offerer")
}

pub(super) fn tpl_uses_target_place(tpl: &QuestTemplate) -> bool {
    tpl.stages.iter().any(|s| s.place_slot == "target_place")
}

pub(super) fn resolve_offer_outcomes(
    raw: &[QuestOutcomeEntry],
    budget_b: f64,
    issuer_id: &str,
    sect_id: &str,
    target_id: &str,
    adv_sect_id: &str,
) -> Vec<QuestOutcomeEntry> {
    let mut out = Vec::new();
    for oc in raw {
        let resolves = match oc.role.as_str() {
            "offerer" | "offerer_ties" => !issuer_id.is_empty(),
            "offerer_sect" | "player" | "" => !sect_id.is_empty() || !issuer_id.is_empty(),
            "adversary" | "adversary_ties" => !target_id.is_empty(),
            "adversary_sect" => !adv_sect_id.is_empty() || !target_id.is_empty(),
            _ => false,
        };
        if !resolves {
            continue;
        }
        let mut entry = oc.clone();
        if let Some(sh) = entry.amount_share {
            let eps = if sh >= 0.0 { 1e-6 } else { -1e-6 };
            entry.resolved_amount = Some((sh * budget_b + eps).floor() as i64);
        }
        out.push(entry);
    }
    out
}

fn has_close_bond(db: &WorldDb, a: PersonId, b: PersonId) -> bool {
    if a == b {
        return true;
    }
    for pk in ["dao_lu", "ket_nghia", "su_do", "kin"] {
        if sim_world::ties::ties_ops::has_pin(db, a, b, pk) {
            return true;
        }
    }
    let (a_s, b_s) = (a.to_string(), b.to_string());
    if let Some(pa) = db.people.get(a)
        && (pa.spouse_id.as_deref() == Some(b_s.as_str())
            || pa.master_id.as_deref() == Some(b_s.as_str())
            || pa.parent_id.as_deref() == Some(b_s.as_str())
            || pa.co_parent_id.as_deref() == Some(b_s.as_str()))
    {
        return true;
    }
    if let Some(pb) = db.people.get(b)
        && (pb.spouse_id.as_deref() == Some(a_s.as_str())
            || pb.master_id.as_deref() == Some(a_s.as_str())
            || pb.parent_id.as_deref() == Some(a_s.as_str())
            || pb.co_parent_id.as_deref() == Some(a_s.as_str()))
    {
        return true;
    }
    false
}

pub(super) fn unspent_targets_for(
    db: &WorldDb,
    params: &QuestOfferParams<'_>,
    cur_region: Option<&str>,
    tpl_id: &str,
) -> Vec<PersonId> {
    let adv_att_max = crate::quests::service::rule_i64("adversary_attitude_max", 30);
    let player_pid = db.ledger.player_id().or_else(|| {
        db.living()
            .iter()
            .copied()
            .find(|&id| db.people.get(id).is_some_and(|p| p.is_player))
    });
    let issuer_pid = params.issuer_id.parse::<PersonId>().ok();
    let mut regional: Vec<PersonId> = Vec::new();
    let mut global: Vec<PersonId> = Vec::new();
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_player || p.is_beast || p.id == params.issuer_id {
            continue;
        }
        // Enforce `adversary_attitude_max` (`30`) and close-bond exclusions (`RC15-4B-P1-12`).
        if crate::events::conditions_custom::attitude_of(p) > adv_att_max {
            continue;
        }
        if player_pid.is_some_and(|pl| has_close_bond(db, pl, pid))
            || issuer_pid.is_some_and(|iss| has_close_bond(db, iss, pid))
        {
            continue;
        }
        if is_pair_spent(params.spent_pairs, tpl_id, &p.id) {
            continue;
        }
        let same_reg = cur_region.is_some_and(|r| {
            p.location_id
                .as_deref()
                .and_then(crate::data_cache::parse_place_id_any)
                .and_then(|pl| db.places.get(pl))
                .and_then(|pl| pl.region_id.as_deref())
                == Some(r)
        });
        if same_reg {
            regional.push(pid);
        }
        global.push(pid);
    }
    let mut pool = if !regional.is_empty() {
        regional
    } else {
        global
    };
    pool.sort_by(|a, b| a.cmp_numeric(*b));
    pool
}

pub(super) fn unspent_alt_places_for(
    db: &WorldDb,
    params: &QuestOfferParams<'_>,
    cur_region: Option<&str>,
    tpl_id: &str,
) -> Vec<String> {
    let Some(r) = cur_region else {
        return Vec::new();
    };
    db.places
        .iter()
        .filter(|(_, pl)| {
            pl.id != params.place_id
                && pl.region_id.as_deref() == Some(r)
                && !pl.hidden.unwrap_or(false)
                && pl.open.as_ref().and_then(Value::as_bool).unwrap_or(true)
                && !is_pair_spent(params.spent_pairs, tpl_id, &pl.id)
        })
        .map(|(_, pl)| pl.id.clone())
        .collect()
}

pub(super) fn template_has_unspent_fact(
    db: &WorldDb,
    params: &QuestOfferParams<'_>,
    cur_region: Option<&str>,
    tpl: &QuestTemplate,
) -> bool {
    let prefix = format!("{}|", tpl.id);
    if !params.spent_pairs.iter().any(|sp| sp.starts_with(&prefix)) {
        return true;
    }
    if tpl_needs_non_offerer_target(tpl) {
        return !unspent_targets_for(db, params, cur_region, &tpl.id).is_empty();
    }
    if tpl_uses_target_place(tpl)
        && !unspent_alt_places_for(db, params, cur_region, &tpl.id).is_empty()
    {
        return true;
    }
    !is_pair_spent(params.spent_pairs, &tpl.id, params.place_id)
}

pub(crate) fn resolve_wealth_amount(oc: &Value, b_val: f64, wealth_cap: i64) -> i64 {
    let raw = if let Some(ra) = oc.get("resolved_amount").and_then(Value::as_i64) {
        ra
    } else if let Some(sh) = oc.get("amount_share").and_then(Value::as_f64) {
        let mag = (sh.abs() * b_val + 1e-6).floor() as i64;
        if sh >= 0.0 { mag } else { -mag }
    } else {
        oc.get("amount")
            .and_then(Value::as_f64)
            .map_or(0, |v| v.trunc() as i64)
    };
    if b_val > 0.0 && wealth_cap >= 0 {
        raw.clamp(-wealth_cap, wealth_cap)
    } else {
        raw
    }
}

pub(crate) fn resolve_role_person(rec: &QuestRecord, role: &str) -> Option<PersonId> {
    let raw = if role == "offerer" {
        rec.fields.get("issuer_id")
    } else {
        rec.fields
            .get("target_id")
            .or_else(|| rec.fields.get("adversary_id"))
    };
    raw.and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .and_then(|s| s.parse::<PersonId>().ok())
}

pub(crate) fn resolve_outcome_sect(db: &WorldDb, rec: &QuestRecord, role: &str) -> Option<SectId> {
    if matches!(role, "offerer_sect" | "player" | "") {
        return rec
            .fields
            .get("sect_id")
            .and_then(Value::as_str)
            .and_then(|s| s.parse::<SectId>().ok())
            .or_else(|| {
                resolve_role_person(rec, "offerer")
                    .and_then(|pid| db.people.get(pid))
                    .and_then(|p| p.parsed_sect_id())
            });
    }
    if role == "adversary_sect" {
        return rec
            .fields
            .get("adversary_sect_id")
            .and_then(Value::as_str)
            .and_then(|s| s.parse::<SectId>().ok())
            .or_else(|| {
                rec.fields
                    .get("target_id")
                    .and_then(Value::as_str)
                    .and_then(|s| s.parse::<SectId>().ok())
            })
            .or_else(|| {
                resolve_role_person(rec, "adversary")
                    .and_then(|pid| db.people.get(pid))
                    .and_then(|p| p.parsed_sect_id())
            });
    }
    None
}

pub(crate) fn outcome_tie_targets(
    db: &WorldDb,
    root_id: PersonId,
    actor_id: PersonId,
) -> Vec<PersonId> {
    let mut out = Vec::new();
    let root_str = root_id.to_string();
    if let Some(mid) = db
        .people
        .get(root_id)
        .and_then(|p| p.master_id.as_deref())
        .and_then(|s| s.parse::<PersonId>().ok())
        && mid != actor_id
        && db.people.get(mid).is_some_and(|p| p.alive && !p.is_player)
    {
        out.push(mid);
    }
    for &pid in db.living() {
        if pid != actor_id
            && pid != root_id
            && !out.contains(&pid)
            && let Some(p) = db.people.get(pid)
            && !p.is_player
            && p.master_id.as_deref() == Some(root_str.as_str())
        {
            out.push(pid);
        }
    }
    out
}

pub(crate) fn apply_npc_wealth_conserved(
    db: &mut WorldDb,
    rec: &QuestRecord,
    pid: PersonId,
    actor_id: PersonId,
    amt: i64,
) -> f64 {
    if pid == actor_id || amt == 0 || db.people.get(pid).is_none_or(|p| !p.alive || p.is_player) {
        return 0.0;
    }
    let npc_h = Holder::Npc(pid);
    if db.markets.is_empty() {
        let cause = MoneyCause::Custom("quest_outcome".to_owned());
        return if amt > 0 {
            db.ledger.mint(&npc_h, amt as f64, &cause).unwrap_or(0.0)
        } else {
            let take = ((-amt) as f64).min(db.ledger.balance(&npc_h).max(0.0));
            -db.ledger.burn(&npc_h, take, &cause).unwrap_or(0.0)
        };
    }
    let cause = MoneyCause::Moved("quest_outcome".to_owned());
    let place_id = rec
        .fields
        .get("place_id")
        .and_then(Value::as_str)
        .unwrap_or("");
    let mk_s = crate::quests::stage_items::resolve_active_market_fallback(db, Some(place_id));
    if amt > 0 {
        let mut rem = amt as f64;
        let mut paid = 0.0;
        if let Some(mk) = mk_s.map(MarketKey) {
            let floor = db.ledger.pool_reserve_floor(&mk);
            if let Ok(got) = db.ledger.transfer_above_floor(
                &Holder::Pool(mk.clone()),
                &npc_h,
                rem,
                floor,
                &cause,
            ) {
                paid += got;
                rem -= got;
            }
            if rem > 0.0 {
                let take = rem.min(db.ledger.balance(&Holder::Stash(mk.clone())).max(0.0));
                if take > 0.0
                    && let Ok(got) = db.ledger.transfer(&Holder::Stash(mk), &npc_h, take, &cause)
                {
                    paid += got;
                }
            }
        }
        paid
    } else {
        let take = ((-amt) as f64).min(db.ledger.balance(&npc_h).max(0.0));
        if take <= 0.0 {
            return 0.0;
        }
        if let Some(mk) = mk_s.map(MarketKey)
            && let Ok(got) = db.ledger.transfer(&npc_h, &Holder::Pool(mk), take, &cause)
        {
            return -got;
        }
        0.0
    }
}

pub(crate) fn apply_npc_injury(
    db: &mut WorldDb,
    pid: PersonId,
    actor_id: PersonId,
    inj: f64,
    vit_floor: f64,
) -> f64 {
    if pid == actor_id || inj <= 0.0 {
        return 0.0;
    }
    let Some(p) = db.people.get_mut(pid) else {
        return 0.0;
    };
    if !p.alive || p.is_player {
        return 0.0;
    }
    let before = p.vitality;
    let after = (before - inj).max(vit_floor);
    p.vitality = after;
    (before - after).max(0.0)
}

pub(crate) fn apply_npc_rank_step(
    db: &mut WorldDb,
    pid: PersonId,
    actor_id: PersonId,
    is_promo: bool,
) -> Option<(String, String)> {
    const LADDER: &[&str] = &["ngoai_mon", "noi_mon", "truong_lao", "tong_chu"];
    if pid == actor_id {
        return None;
    }
    let p = db.people.get_mut(pid)?;
    if !p.alive || p.is_player {
        return None;
    }
    let cur = p.sect_rank.as_deref().unwrap_or("").to_owned();
    let pos = LADDER.iter().position(|&r| r == cur)?;
    if pos == LADDER.len() - 1 {
        return None;
    }
    let next_pos = if is_promo {
        pos + 1
    } else {
        pos.checked_sub(1)?
    };
    if next_pos >= LADDER.len() - 1 {
        return None;
    }
    let next = LADDER[next_pos].to_owned();
    p.sect_rank = Some(next.clone());
    db.mark_hook_dirty(pid);
    Some((cur, next))
}

pub(crate) fn war_quest_shift_for_tier(tier: &str) -> i64 {
    if let Some(cached) = crate::data_cache::get_cached_story_data()
        && let Some(m) = cached
            .quest_rules
            .config
            .get("war_quest_warscore_shift")
            .and_then(DataVal::as_map)
        && let Some(v) = m
            .get(tier)
            .or_else(|| m.get("errand"))
            .and_then(DataVal::as_i64)
    {
        return v.max(1);
    }
    match tier {
        "errand" => 3,
        "major" | "legendary" => 8,
        _ => 5,
    }
}
