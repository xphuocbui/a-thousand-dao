//! Sect diplomacy, policy levers, player diplomacy pricing, and starter companion selection
//! split from `sects.rs`, `sects_shop.rs`, and `world_misc_sect.rs`.

use serde_json::Value;
use sim_api::Reply;
use sim_core::fnv1a_64_str;
use sim_data::DataVal;
use sim_state::{Holder, MoneyCause};
use sim_world::sects::members::{apply_sect_lever, standing_key};
use sim_world::sects::wars::{DiplomacyAction, diplomacy_action_gated_with_gd};

use crate::actions::{ActionCtx, ack, err, parse_sect_id};
use crate::views::resolve_person_id;

/// Scaled costs & cooldown for player sect diplomacy and Elder/Head levers
/// (`sects_members.json:politics.player_diplomacy`, `RC14-5A-10`, `RC14-5A-11`).
#[derive(Debug, Clone, Copy)]
pub(crate) struct PlayerDiploCosts {
    pub stone_cost: f64,
    pub contrib_cost: f64,
    pub cooldown_seasons: i64,
}

/// Canonical ladder rank matching `sect_politics.gd:canonical_ladder_rank`.
pub(crate) fn canonical_ladder_rank(rank: &str) -> &str {
    match rank.trim() {
        "thai_thuong" | "retired_head" | "khach_khanh" => "truong_lao",
        "chan_truyen" | "chap_su" => "noi_mon",
        "tap_dich" => "ngoai_mon",
        other => other,
    }
}

/// Parses `politics.player_diplomacy` costs & cooldowns from `GameData` (`RC14-5A-10`, `RC14-5A-11`).
pub(crate) fn player_diplo_costs(
    gd: Option<&sim_data::GameData>,
    action_id: &str,
    realm_idx: i64,
    rank: &str,
) -> PlayerDiploCosts {
    let pd = gd
        .and_then(|g| g.sects_members.config.get("politics"))
        .and_then(|p| p.get("player_diplomacy"));
    let r_mult = |key: &str, def: &[f64]| -> f64 {
        if let Some(list) = pd.and_then(|v| v.get(key)).and_then(DataVal::as_list)
            && !list.is_empty()
        {
            let i = realm_idx.clamp(0, (list.len() - 1) as i64) as usize;
            if let Some(f) = list[i].as_f64() {
                return f;
            }
        }
        def[realm_idx.clamp(0, (def.len() - 1) as i64) as usize]
    };
    let stone_mult = r_mult("realm_stone_mult", &[1.0, 1.5, 3.0, 6.0, 12.0]);
    let contrib_mult = r_mult("realm_contrib_mult", &[1.0, 1.0, 1.0, 1.5, 2.0]);
    let canon = canonical_ladder_rank(rank);
    let rank_mult = pd
        .and_then(|v| v.get("rank_stone_mult"))
        .and_then(|m| m.get(canon))
        .and_then(DataVal::as_f64)
        .unwrap_or(if canon == "truong_lao" { 1.25 } else { 1.0 });
    let levers = pd.and_then(|v| v.get("levers"));
    let (sec, def_lt, def_cp, def_cd, lt_key, cp_key) = match action_id {
        "truce" => (
            pd.and_then(|v| v.get("truce")),
            300.0,
            200.0,
            4,
            "stone_cost",
            "contrib_cost",
        ),
        "rally" => (
            pd.and_then(|v| v.get("rally")),
            120.0,
            0.0,
            4,
            "stone_cost",
            "contrib_cost",
        ),
        "envoy" => (
            pd.and_then(|v| v.get("envoy")),
            200.0,
            150.0,
            4,
            "stone_cost",
            "contrib_cost",
        ),
        "vassal_decree" => (
            levers.and_then(|v| v.get("vassal_decree")),
            200.0,
            120.0,
            4,
            "soothe_stone_cost",
            "soothe_contrib_cost",
        ),
        "nudge_dial" => (
            levers.and_then(|v| v.get("nudge_dial")),
            150.0,
            150.0,
            4,
            "stone_cost",
            "contrib_cost",
        ),
        "petition_thien_xu" => (
            levers.and_then(|v| v.get("petition_thien_xu")),
            300.0,
            200.0,
            6,
            "stone_cost",
            "contrib_cost",
        ),
        _ => (None, 100.0, 50.0, 4, "stone_cost", "contrib_cost"),
    };
    let base_lt = sec
        .and_then(|s| s.get(lt_key))
        .and_then(DataVal::as_f64)
        .unwrap_or(def_lt);
    let base_cp = sec
        .and_then(|s| s.get(cp_key))
        .and_then(DataVal::as_f64)
        .unwrap_or(def_cp);
    let cd = sec
        .and_then(|s| s.get("cooldown_seasons"))
        .and_then(DataVal::as_i64)
        .unwrap_or(def_cd)
        .max(1);
    let head_mult = if action_id == "nudge_dial" && canon == "tong_chu" {
        sec.and_then(|s| s.get("head_contrib_mult"))
            .and_then(DataVal::as_f64)
            .unwrap_or(0.5)
    } else {
        1.0
    };
    PlayerDiploCosts {
        stone_cost: if base_lt > 0.0 {
            sim_core::gmath::round(base_lt * stone_mult * rank_mult)
        } else {
            0.0
        },
        contrib_cost: if base_cp > 0.0 {
            sim_core::gmath::round(base_cp * contrib_mult * head_mult)
        } else {
            0.0
        },
        cooldown_seasons: cd,
    }
}

fn active_war_between(
    db: &sim_state::WorldDb,
    a: sim_core::SectId,
    b: Option<sim_core::SectId>,
) -> bool {
    let a_s = a.to_string();
    let b_s = b.map(|x| x.to_string());
    let from_wars = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter().any(|w| {
                let wa = w.get("a").and_then(Value::as_str).unwrap_or("");
                let wd = w.get("d").and_then(Value::as_str).unwrap_or("");
                let active = w
                    .get("status")
                    .and_then(Value::as_str)
                    .is_none_or(|st| st == "active");
                if !active {
                    return false;
                }
                match b_s.as_deref() {
                    Some(ts) => (wa == a_s && wd == ts) || (wa == ts && wd == a_s),
                    None => wa == a_s || wd == a_s,
                }
            })
        });
    if from_wars {
        return true;
    }
    db.sects
        .get(a)
        .and_then(|s| s.relation.as_ref()?.as_object())
        .is_some_and(|rel| match b_s.as_deref() {
            Some(ts) => rel.get(ts).and_then(Value::as_str) == Some("war"),
            None => rel.values().any(|v| v.as_str() == Some("war")),
        })
}

/// Evaluates conserved 50/50 treasury co-pay eligibility and returns the co-pay share in LT.
pub(crate) fn compute_treasury_copay_lt(
    ctx: &ActionCtx<'_>,
    sid: sim_core::SectId,
    actor_rank: &str,
    total_lt: f64,
) -> Result<f64, (&'static str, String)> {
    if !matches!(canonical_ladder_rank(actor_rank), "truong_lao" | "tong_chu") {
        return Err((
            "copay_rank_too_low",
            "Only elders or the sect head may use treasury co-pay.".to_owned(),
        ));
    }
    let used_year = ctx
        .db
        .sects
        .get(sid)
        .and_then(|s| s.extras.get("last_treasury_copay_year"))
        .and_then(Value::as_i64);
    if used_year == Some(i64::from(ctx.year)) {
        return Err((
            "copay_cooldown",
            "Sect treasury co-pay has already been used this year.".to_owned(),
        ));
    }
    let treasury = ctx.db.ledger.sect_treasury(sid).max(0.0);
    let floor = (treasury * 0.25).round().max(250.0);
    let copay = (total_lt * 0.5).floor().max(0.0);
    if copay <= 0.0 || treasury - copay + 1e-9 < floor {
        return Err((
            "copay_solvency_floor",
            format!("Treasury ({treasury:.0} LT) cannot cover {copay:.0} LT co-pay above {floor:.0} LT floor."),
        ));
    }
    Ok(copay)
}

pub fn diplomacy_cmd(
    target_sect_id: &str,
    action: &str,
    use_treasury_copay: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let (dip, canon_action) = match action {
        "truce" | "propose_truce" => (DiplomacyAction::ProposeTruce, "truce"),
        "rally" | "war" => (DiplomacyAction::RallyWarBanner, "rally"),
        "envoy" | "ally" => (DiplomacyAction::SendPactEnvoy, "envoy"),
        _ => return err("unknown_diplomacy_action", "unknown_diplomacy_action"),
    };
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some((actor_sid, actor_rank, actor_realm)) = ctx.db.people.get(pid).and_then(|p| {
        Some((
            p.parsed_sect_id()?,
            p.sect_rank.clone().unwrap_or_default(),
            p.realm_index,
        ))
    }) else {
        return err("not_in_sect", "not_in_sect");
    };
    // RC14-5A-10: Match `wars_diplomacy::diplomacy_action_gated_with_gd` (`noi_mon` allowed for Rally).
    let canon_rank = canonical_ladder_rank(&actor_rank);
    let rank_ok = match dip {
        DiplomacyAction::RallyWarBanner => {
            matches!(canon_rank, "noi_mon" | "truong_lao" | "tong_chu")
        }
        DiplomacyAction::ProposeTruce | DiplomacyAction::SendPactEnvoy => {
            matches!(canon_rank, "truong_lao" | "tong_chu")
        }
    };
    if !rank_ok {
        return err(
            "rank_too_low",
            "Your sect rank is too low for this diplomatic action.",
        );
    }
    let Some(target_sid) = parse_sect_id(target_sect_id) else {
        return err("unknown_sect", "unknown target sect");
    };
    if target_sid == actor_sid {
        return err(
            "invalid_target",
            "Cannot conduct diplomacy with your own sect.",
        );
    }
    let Some(target_sect) = ctx.db.sects.get(target_sid) else {
        return err("unknown_sect", "unknown target sect");
    };
    if target_sect.status.as_deref() != Some("active") {
        return err("sect_fallen", "Target sect is no longer active.");
    }
    let at_war_pair = active_war_between(ctx.db, actor_sid, Some(target_sid));
    if matches!(
        dip,
        DiplomacyAction::ProposeTruce | DiplomacyAction::RallyWarBanner
    ) && !at_war_pair
    {
        return err("not_at_war", "These sects are not currently at war.");
    }
    if matches!(dip, DiplomacyAction::SendPactEnvoy) && active_war_between(ctx.db, actor_sid, None)
    {
        return err("at_war", "Propose a truce before sending a pact envoy.");
    }
    let abs_s = ctx.abs_season();
    let costs = player_diplo_costs(ctx.game_data, canon_action, actor_realm, &actor_rank);
    let cd_key = format!("last_diplo_{canon_action}_season");
    let last_s = ctx
        .db
        .sects
        .get(actor_sid)
        .and_then(|s| s.extras.get(&cd_key))
        .and_then(Value::as_i64)
        .unwrap_or(-999);
    if abs_s - last_s < costs.cooldown_seasons {
        return err(
            "cooldown",
            "This diplomatic action is on cooldown until next year.",
        );
    }
    let have_cp = ctx
        .db
        .standing
        .get(&standing_key(actor_sid, pid))
        .map_or(0.0, |s| s.contribution);
    if have_cp + 1e-9 < costs.contrib_cost {
        return err(
            "insufficient_contribution",
            format!(
                "Need {:.0} contribution (have {have_cp:.0}).",
                costs.contrib_cost
            ),
        );
    }
    let payer = ctx.holder_of(pid);
    let copay_lt = if use_treasury_copay && costs.stone_cost > 0.0 {
        match compute_treasury_copay_lt(ctx, actor_sid, &actor_rank, costs.stone_cost) {
            Ok(c) => c,
            Err((code, msg)) => return err(code, msg),
        }
    } else {
        0.0
    };
    let player_need = (costs.stone_cost - copay_lt).max(0.0);
    if ctx.db.ledger.balance(&payer) + 1e-9 < player_need {
        return err(
            "insufficient_stones",
            format!("Need {player_need:.0} LT."),
        );
    }
    if copay_lt > 0.0
        && let Err(e) = ctx.db.ledger.transfer(
            &Holder::Sect(actor_sid),
            &payer,
            copay_lt,
            &MoneyCause::Moved("sect_treasury_copay".to_owned()),
        )
    {
        return err("ledger_error", e.to_string());
    }
    if diplomacy_action_gated_with_gd(
        ctx.db,
        ctx.game_data,
        actor_sid,
        target_sid,
        pid,
        dip,
        abs_s,
    ) {
        if copay_lt > 0.0
            && let Some(sect) = ctx.db.sects.get_mut(actor_sid)
        {
            sect.extras.insert(
                "last_treasury_copay_year".to_owned(),
                serde_json::json!(ctx.year),
            );
        }
        ack("sect_diplomacy", format!("{action} -> {target_sect_id}"))
    } else {
        if copay_lt > 0.0 {
            let _ = ctx.db.ledger.transfer(
                &payer,
                &Holder::Sect(actor_sid),
                copay_lt,
                &MoneyCause::Moved("sect_treasury_copay_refund".to_owned()),
            );
        }
        err("diplomacy_failed", "diplomacy action refused")
    }
}

pub fn lever_cmd(
    lever_id: &str,
    value: f64,
    use_treasury_copay: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    const VALID_DIALS: &[&str] = &[
        "tax",
        "expansion",
        "openness",
        "war_readiness",
        "recruitment",
    ];
    let dial = lever_id.trim();
    if !VALID_DIALS.contains(&dial) {
        return err(
            "invalid_lever",
            format!("Unknown sect policy dial '{dial}'."),
        );
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some((sid, actor_rank, actor_realm)) = ctx.db.people.get(pid).and_then(|p| {
        Some((
            p.parsed_sect_id()?,
            p.sect_rank.clone().unwrap_or_default(),
            p.realm_index,
        ))
    }) else {
        return err("not_in_sect", "not_in_sect");
    };
    if !matches!(
        canonical_ladder_rank(&actor_rank),
        "truong_lao" | "tong_chu"
    ) {
        return err(
            "insufficient_rank",
            "Only elders or the sect head may pull sect levers.",
        );
    }
    let delta = if value.is_finite() {
        value.round().clamp(-1.0, 1.0) as i64
    } else {
        return err("invalid_value", "lever value must be finite");
    };
    if delta == 0 {
        return err("invalid_value", "lever delta must be non-zero");
    }
    let skey = standing_key(sid, pid);
    let (st_val, have_cp, expelled) = ctx.db.standing.get(&skey).map_or((0.0, 0.0, false), |s| {
        (
            s.standing,
            s.contribution,
            s.extras
                .get("expelled_from_sect")
                .and_then(Value::as_bool)
                .unwrap_or(false),
        )
    });
    if expelled || st_val <= -30.0 {
        return err("hostile_standing", "Your sect treats you as hostile.");
    }
    // IC-W15-M2-07 (`RC15-5A-33`): every refusal `apply_sect_lever` can raise is checked first.
    if ctx
        .db
        .sects
        .get(sid)
        .is_none_or(|s| s.status.as_deref().unwrap_or("active") != "active")
    {
        return err("sect_inactive", "This sect is no longer active.");
    }
    let costs = player_diplo_costs(ctx.game_data, "nudge_dial", actor_realm, &actor_rank);
    let abs_s = ctx.abs_season();
    let cd_key = "last_lever_nudge_dial_season";
    let last_s = ctx
        .db
        .sects
        .get(sid)
        .and_then(|s| s.extras.get(cd_key))
        .and_then(Value::as_i64)
        .unwrap_or(-999);
    if abs_s - last_s < costs.cooldown_seasons {
        return err(
            "cooldown",
            "This sect dial lever is on cooldown until next year.",
        );
    }
    if let Some(gd) = ctx.game_data
        && let Some(sect) = ctx.db.sects.get_mut(sid)
        && sect.dials.is_none()
        && let Some(arch) = gd.sects_members.sect_archetypes.get(&sect.key)
        && let Some(preset) = gd.sects_members.archetype_dials.get(arch)
    {
        let map = preset
            .iter()
            .map(|(k, &v)| (k.clone(), Value::Number(v.into())))
            .collect();
        sect.dials = Some(Value::Object(map));
    }
    let ck_exp_max = ctx
        .game_data
        .and_then(|gd| {
            gd.sects_members
                .config
                .get("politics")?
                .get("compact_keeper")?
                .get("expansion_max")
        })
        .and_then(DataVal::as_i64)
        .unwrap_or(1)
        .clamp(0, 4);
    let (cur_val, cap_hi) = ctx.db.sects.get(sid).map_or((2, 4), |s| {
        let is_ck = s.key == "thien_xu"
            || s.archetype.as_deref() == Some("compact_keeper")
            || s.doctrine.as_ref().and_then(Value::as_str) == Some("compact_keeper")
            || s.extras.get("doctrine").and_then(Value::as_str) == Some("compact_keeper")
            || ctx.game_data.is_some_and(|gd| {
                gd.sects_members
                    .sect_archetypes
                    .get(&s.key)
                    .map(String::as_str)
                    == Some("compact_keeper")
            });
        let cur = s
            .dials
            .as_ref()
            .and_then(|d| d.get(dial))
            .and_then(Value::as_i64)
            .unwrap_or(2);
        (
            cur,
            if is_ck && dial == "expansion" {
                ck_exp_max
            } else {
                4
            },
        )
    });
    if (cur_val + delta).clamp(0, cap_hi) == cur_val {
        return err(
            "dial_at_bound",
            format!("Dial '{dial}' is already at its limit ({cur_val})."),
        );
    }
    if have_cp + 1e-9 < costs.contrib_cost {
        return err(
            "insufficient_contribution",
            format!(
                "Need {:.0} contribution (have {have_cp:.0}).",
                costs.contrib_cost
            ),
        );
    }
    let payer = ctx.holder_of(pid);
    let copay_lt = if use_treasury_copay && costs.stone_cost > 0.0 {
        match compute_treasury_copay_lt(ctx, sid, &actor_rank, costs.stone_cost) {
            Ok(c) => c,
            Err((code, msg)) => return err(code, msg),
        }
    } else {
        0.0
    };
    let player_charge = (costs.stone_cost - copay_lt).max(0.0);
    if ctx.db.ledger.balance(&payer) + 1e-9 < player_charge {
        return err(
            "insufficient_stones",
            format!("Need {player_charge:.0} LT."),
        );
    }
    if player_charge > 0.0
        && let Err(e) = ctx.db.ledger.transfer(
            &payer,
            &Holder::Sect(sid),
            player_charge,
            &MoneyCause::Moved("sect_dial_nudge".to_owned()),
        )
    {
        return err("ledger_error", e.to_string());
    }
    if costs.contrib_cost > 0.0
        && let Some(st) = ctx.db.standing.get_mut(&skey)
    {
        st.contribution = (st.contribution - costs.contrib_cost).max(0.0);
    }
    let failure = match apply_sect_lever(ctx.db, sid, dial, delta) {
        Ok(res) if res.ok => {
            if let Some(sect) = ctx.db.sects.get_mut(sid) {
                sect.extras
                    .insert(cd_key.to_owned(), serde_json::json!(abs_s));
                if copay_lt > 0.0 {
                    sect.extras.insert(
                        "last_treasury_copay_year".to_owned(),
                        serde_json::json!(ctx.year),
                    );
                }
            }
            return ack("sect_lever", res.detail);
        }
        Ok(res) => err(&res.code, res.detail),
        Err(e) => err("sect_error", e.to_string()),
    };
    // The lever did nothing: return the stones and contribution it was charged.
    if player_charge > 0.0 {
        let _ = ctx.db.ledger.transfer(
            &Holder::Sect(sid),
            &payer,
            player_charge,
            &MoneyCause::Moved("sect_dial_nudge_refund".to_owned()),
        );
    }
    if let Some(st) = ctx.db.standing.get_mut(&skey) {
        st.contribution = have_cp;
    }
    failure
}

/// Deterministic sect-matched T0 beast family / insect species (`market.gd:2575-2615`, `RC14-5A-32`).
pub(crate) fn pick_sect_starter_companion(
    ctx: &ActionCtx<'_>,
    sid: sim_core::SectId,
    kind: &str,
) -> (String, String, String) {
    let mut sect_els: Vec<String> = Vec::new();
    if let Some(sect) = ctx.db.sects.get(sid) {
        let mut push_el = |e: &str| {
            if !e.is_empty() && !sect_els.iter().any(|x| x == e) {
                sect_els.push(e.to_owned());
            }
        };
        for el in sect
            .leans
            .iter()
            .chain(sect.lineage_elements.iter())
            .chain(sect.accepted_variants.iter())
        {
            push_el(el);
        }
        for e in sect
            .extras
            .get("elements")
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
            .filter_map(Value::as_str)
        {
            push_el(e);
        }
        if let Some(e) = sect.extras.get("element").and_then(Value::as_str) {
            push_el(e);
        }
    }
    let is_insect = kind == "insect_brood";
    let (el_key, salt, suffix, fallback) = if is_insect {
        (
            "element",
            "sp",
            "Brood",
            ("thiet_khai", "Spirit Insect Brood", "kim"),
        )
    } else {
        (
            "default_element",
            "fam",
            "Egg",
            ("crane_raptor", "Spirit Beast Egg", "phong"),
        )
    };
    let catalog = ctx.game_data.and_then(|gd| {
        if is_insect {
            gd.creatures_linh_trung
                .config
                .get("species")
                .and_then(DataVal::as_map)
        } else {
            gd.creatures_linh_thu
                .config
                .get("beast_families")
                .and_then(DataVal::as_map)
        }
    });
    if let Some(map) = catalog {
        let mut order: Vec<String> = if is_insect {
            Vec::new()
        } else {
            ctx.game_data
                .and_then(|gd| {
                    gd.creatures_linh_thu
                        .config
                        .get("family_inference_order")?
                        .as_list()
                })
                .map(|l| {
                    l.iter()
                        .filter_map(DataVal::as_str)
                        .filter(|k| map.contains_key(*k))
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default()
        };
        if order.is_empty() {
            order = map.keys().cloned().collect();
            order.sort();
        }
        let fit: Vec<String> = order
            .iter()
            .filter(|k| {
                let el = map
                    .get(*k)
                    .and_then(|v| v.get(el_key))
                    .and_then(DataVal::as_str)
                    .unwrap_or("");
                !sect_els.is_empty() && sect_els.iter().any(|s| s == el)
            })
            .cloned()
            .collect();
        let pool = if fit.is_empty() { &order } else { &fit };
        if !pool.is_empty() {
            let idx =
                (fnv1a_64_str(&format!("sect_beast_hall:{salt}:{sid}")) as usize) % pool.len();
            let id = pool[idx].clone();
            let entry = map.get(&id);
            let el = entry
                .and_then(|v| v.get(el_key))
                .and_then(DataVal::as_str)
                .unwrap_or(fallback.2)
                .to_owned();
            let nm = entry
                .and_then(|v| v.get("name"))
                .and_then(DataVal::as_str)
                .map_or_else(|| fallback.1.to_owned(), |n| format!("{n} {suffix}"));
            return (id, nm, el);
        }
    }
    (
        fallback.0.to_owned(),
        fallback.1.to_owned(),
        fallback.2.to_owned(),
    )
}
