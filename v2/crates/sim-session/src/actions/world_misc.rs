//! Extended auction, shadow market, barter tier-1, loadout presets, sect levers, clues & world ops.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{AuctionId, PersonId};
use sim_data::DataVal;
use sim_state::{Holder, MoneyCause, parse_prefixed_id};
use sim_world::auctions::{auction_jump_bid, auction_proxy_bid};

use crate::actions::{ActionCtx, ack, err, parse_sect_id};
use crate::views::resolve_person_id;

#[path = "world_misc_auction.rs"]
mod world_misc_auction;
#[path = "world_misc_ops.rs"]
mod world_misc_ops;
use world_misc_auction::{
    SimpleItemSpec, grant_simple_item, op_barter_tier1, op_buy_shadow_lot, op_fence_shadow_item,
    op_sell_phu_bao,
};
use world_misc_ops::{
    op_blink, op_commission_gp, op_corroborate_clue, op_discard_clue, op_enter_tournament,
    op_quest_ask_work, op_scavenge_ruin, op_search, op_teleport, op_toggle_gp_access,
    op_track_set_rumor,
};

/// Dispatches all 7 `Command::AuctionExtraOp` verbs.
pub fn handle_auction_extra_op(
    op: &str,
    auction_id: &str,
    lot_id: Option<&str>,
    bid_lt: Option<f64>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    match op.trim() {
        "auction_proxy_bid" => {
            let max_bid = bid_lt.unwrap_or(100.0).floor().max(1.0) as i64;
            let out = auction_proxy_bid(ctx.db, pid, auction_id, max_bid, ctx.abs_season());
            if out.ok {
                ack(
                    "auction_proxy_bid",
                    format!("proxy bid {max_bid} LT on {auction_id}"),
                )
            } else {
                let reason = out.reason.clone();
                err(&reason, reason.clone())
            }
        }
        "auction_jump_bid" => {
            let jump_pct = bid_lt.unwrap_or(0.15).clamp(0.05, 1.0);
            let out = auction_jump_bid(ctx.db, pid, auction_id, jump_pct, ctx.abs_season());
            if out.ok {
                ack(
                    "auction_jump_bid",
                    format!("jump bid +{jump_pct:.2} on {auction_id}"),
                )
            } else {
                let reason = out.reason.clone();
                err(&reason, reason.clone())
            }
        }
        "watch_auction" => {
            let Some(aid) = parse_prefixed_id::<AuctionId>("c", auction_id) else {
                return err("unknown_auction", "unknown_auction");
            };
            if ctx.db.auctions.get(aid).is_none() {
                return err("unknown_auction", "unknown_auction");
            }
            ctx.watched_targets
                .insert(auction_id.to_owned(), "auction".to_owned());
            ack("watch_auction", format!("watching auction {auction_id}"))
        }
        "barter_tier1" => op_barter_tier1(pid, lot_id.unwrap_or(auction_id), bid_lt, ctx),
        "fence_shadow_item" => op_fence_shadow_item(pid, lot_id, ctx),
        "buy_shadow_lot" => op_buy_shadow_lot(pid, lot_id, bid_lt, ctx),
        "sell_phu_bao_collector" => op_sell_phu_bao(pid, lot_id, ctx),
        other => err(
            "unknown_auction_extra_op",
            format!("Unknown auction/economy op '{other}'."),
        ),
    }
}

/// Dispatches all 23 `Command::WorldMiscOp` verbs.
pub fn handle_world_misc_op(
    op: &str,
    target_id: Option<&str>,
    aux_id: Option<&str>,
    flag: Option<bool>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    match op.trim() {
        "apply_advisor_prep_preset" => set_person_extra_str(
            ctx,
            pid,
            "advisor_prep_preset",
            target_id.unwrap_or("default"),
            op,
        ),
        "set_combat_belt_pill" => {
            set_person_extra_str(ctx, pid, "combat_belt_pill", target_id.unwrap_or(""), op)
        }
        "set_si_chosen_tag" => {
            set_person_extra_str(ctx, pid, "si_chosen_tag", target_id.unwrap_or(""), op)
        }
        "reorder_plain_art" => op_reorder_plain_art(pid, target_id, aux_id, ctx),
        "set_prep_choice_preset" => op_set_prep_choice(pid, target_id, aux_id, ctx),
        "buy_sect_starter_companion" => op_buy_sect_starter_companion(pid, target_id, aux_id, ctx),
        "learn_sect_diagram" => op_learn_sect_diagram(pid, target_id, ctx),
        "pin_sovereign_priority" => op_pin_sovereign_priority(pid, target_id, aux_id, ctx),
        "use_sect_lever_petition_thien_xu" => op_petition_thien_xu(pid, ctx),
        "use_sect_lever_vassal" => op_sect_lever_vassal(pid, target_id, aux_id, ctx),
        "use_sovereign_treasury_copay" => {
            err("deprecated_standalone_copay", "deprecated_standalone_copay")
        }
        "blink" => op_blink(pid, target_id, ctx),
        "teleport" => op_teleport(pid, target_id, ctx),
        "commission_own_great_project" => op_commission_gp(pid, target_id, aux_id, ctx),
        "toggle_great_project_access" => op_toggle_gp_access(pid, target_id, flag, ctx),
        "corroborate_discovery_clue" => op_corroborate_clue(target_id, aux_id, ctx),
        "discard_discovery_clue" => op_discard_clue(target_id, ctx),
        "track_set_rumor" => op_track_set_rumor(target_id, ctx),
        "search" => op_search(pid, ctx),
        "scavenge_ruin" => op_scavenge_ruin(pid, target_id, ctx),
        "enter_evergreen_tournament" => op_enter_tournament(pid, ctx),
        "quest_ask_work" => op_quest_ask_work(pid, target_id, ctx),
        "retire_peacefully" => {
            if ctx.db.people.get(pid).map_or(0, |p| p.realm_index) < 4 {
                return err("not_at_pinnacle", "not_at_pinnacle");
            }
            *ctx.observer_mode = true;
            ctx.session.playthrough_mode = "observer".to_owned();
            ack("retire_peacefully", "retired peacefully".to_owned())
        }
        "end_playthrough" => {
            if !ctx.session.life_over {
                return err("no_succession_waiting", "No succession is waiting to end.");
            }
            *ctx.observer_mode = true;
            ctx.session.playthrough_mode = "observer".to_owned();
            ack("end_playthrough", "playthrough ended".to_owned())
        }
        other => err(
            "unknown_world_misc_op",
            format!("Unknown world misc op '{other}'."),
        ),
    }
}

fn op_reorder_plain_art(
    pid: PersonId,
    target_id: Option<&str>,
    aux_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let art_id = target_id.map(str::trim).unwrap_or("");
    let in_pool = !art_id.is_empty()
        && ctx
            .db
            .people
            .get(pid)
            .is_some_and(|p| p.techniques.contains_key(&art_id.to_owned()));
    if !in_pool {
        return err("art_not_in_pool", "art_not_in_pool");
    }
    let desired_idx = aux_id.and_then(|s| s.parse::<usize>().ok()).unwrap_or(0);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let mut order: Vec<String> = p
            .extras
            .get("plain_art_order")
            .and_then(Value::as_array)
            .map(|a| {
                a.iter()
                    .filter_map(Value::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_else(|| p.techniques.keys().cloned().collect());
        order.retain(|x| x != art_id);
        let pos = desired_idx.min(order.len());
        order.insert(pos, art_id.to_owned());
        p.extras.insert(
            "plain_art_order".to_owned(),
            Value::Array(order.into_iter().map(Value::String).collect()),
        );
    }
    ack("reorder_plain_art", format!("reordered art '{art_id}'"))
}

fn op_set_prep_choice(
    pid: PersonId,
    target_id: Option<&str>,
    aux_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let slot = target_id.map(str::trim).unwrap_or("");
    let unlocked = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.extras.get(&format!("prep_unlocked:{slot}")))
        .and_then(Value::as_bool)
        .unwrap_or(false);
    if !unlocked {
        return err(
            "prep_not_unlocked",
            format!("Preparation choice '{slot}' is not unlocked."),
        );
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras.insert(
            format!("prep_choice_preset:{slot}"),
            Value::String(aux_id.unwrap_or("default").to_owned()),
        );
    }
    ack(
        "set_prep_choice_preset",
        format!("set prep preset '{slot}'"),
    )
}

fn op_buy_sect_starter_companion(
    pid: PersonId,
    target_id: Option<&str>,
    aux_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(sid) = target_id.and_then(parse_sect_id) else {
        return err("sect_inactive", "sect_inactive");
    };
    if ctx
        .db
        .sects
        .get(sid)
        .is_none_or(|s| s.status.as_deref().unwrap_or("active") != "active")
    {
        return err("sect_inactive", "sect_inactive");
    }
    let kind = aux_id.map(str::trim).unwrap_or("beast_egg");
    if !matches!(kind, "beast_egg" | "insect_brood") {
        return err(
            "invalid_companion_kind",
            format!("Only 'beast_egg' or 'insect_brood' may be bought (got '{kind}')."),
        );
    }
    let already = ctx.db.people.get(pid).is_some_and(|p| {
        p.extras
            .get("bought_sect_starter_companion")
            .and_then(Value::as_bool)
            .unwrap_or(false)
    });
    if already {
        return err(
            "already_claimed",
            "Starter companion may only be claimed once per life.",
        );
    }
    let cost = 50.0;
    let payer = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&payer) + 1e-9 < cost {
        return err(
            "insufficient_stones",
            "insufficient stones for starter companion",
        );
    }
    let _ = ctx.db.ledger.transfer(
        &payer,
        &Holder::Sect(sid),
        cost,
        &MoneyCause::Moved("starter_companion".to_owned()),
    );
    let name = if kind == "insect_brood" {
        "Spirit Insect Brood"
    } else {
        "Spirit Beast Egg"
    };
    grant_simple_item(
        ctx,
        pid,
        SimpleItemSpec {
            tpl: kind,
            name,
            kind,
            qty: 1.0,
            tier: 1,
            grade: 0,
            value: cost,
            extras: sim_core::OrdMap::new(),
        },
    );
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras.insert(
            "bought_sect_starter_companion".to_owned(),
            Value::Bool(true),
        );
    }
    ack(
        "buy_sect_starter_companion",
        format!("purchased starter companion ({kind})"),
    )
}

fn op_learn_sect_diagram(pid: PersonId, target_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let Some((sid, sect_key, realm_idx, rank, skill_lv, already)) =
        ctx.db.people.get(pid).and_then(|p| {
            let sid = p.parsed_sect_id()?;
            let sk = ctx.db.sects.get(sid)?.key.clone();
            let diag = target_id.map(str::trim).unwrap_or("");
            let has = p.known_diagrams.iter().any(|v| v.as_str() == Some(diag));
            let tp = p
                .skills
                .as_ref()
                .and_then(|m| m.get("tran_phap"))
                .map_or(0, |s| s.level);
            Some((
                sid,
                sk,
                p.realm_index,
                p.sect_rank.clone().unwrap_or_default(),
                tp,
                has,
            ))
        })
    else {
        return err("no_sect", "Join a sect to learn its formations.");
    };
    let diag = target_id.map(str::trim).unwrap_or("");
    let Some(ddef) = (!diag.is_empty())
        .then(|| gd.crafting_diagrams.diagrams.get_by_key(diag))
        .flatten()
    else {
        return err(
            "unknown_diagram",
            format!("Unknown formation diagram '{diag}'."),
        );
    };
    if already {
        return err("already_known", "You already know that formation.");
    }
    let taught = gd.sects_teaching.sects.get(&sect_key).and_then(|list| {
        list.iter()
            .find(|e| e.get("id").and_then(DataVal::as_str) == Some(diag))
    });
    let Some(entry) = taught else {
        return err("not_taught", "Your sect does not teach that formation.");
    };
    let need_rank = entry
        .get("rank")
        .and_then(DataVal::as_str)
        .unwrap_or("ngoai_mon");
    if sim_world::sects::members::rank_order(&rank)
        < sim_world::sects::members::rank_order(need_rank)
    {
        return err("rank_too_low", format!("Taught to {need_rank} and above."));
    }
    let min_realm = ddef
        .fields
        .get("realm_min")
        .and_then(DataVal::as_i64)
        .unwrap_or(0);
    let min_skill = ddef
        .fields
        .get("skill_min")
        .and_then(DataVal::as_i64)
        .unwrap_or(0);
    if realm_idx < min_realm {
        return err("realm_too_low", format!("Needs realm {min_realm}."));
    }
    if skill_lv < min_skill {
        return err(
            "skill_too_low",
            format!("Needs Trận Pháp level {min_skill}."),
        );
    }
    let cost_cp = sim_world::sects::members::teaching_contrib_cost(gd, ddef.grade as usize);
    let key = sim_world::sects::members::standing_key(sid, pid);
    let have_cp = ctx.db.standing.get(&key).map_or(0.0, |s| s.contribution);
    if have_cp + 1e-9 < cost_cp {
        return err(
            "insufficient_contribution",
            format!("Costs {cost_cp:.0} contribution (have {have_cp:.0})."),
        );
    }
    if let Some(st) = ctx.db.standing.get_mut(&key) {
        st.contribution = (st.contribution - cost_cp).max(0.0);
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.known_diagrams.push(Value::String(diag.to_owned()));
    }
    ack(
        "learn_sect_diagram",
        format!("learned diagram '{diag}' (spent {cost_cp:.0} contrib)"),
    )
}

fn op_pin_sovereign_priority(
    pid: PersonId,
    target_id: Option<&str>,
    aux_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some((sid, is_head)) = ctx.db.people.get(pid).and_then(|p| {
        Some((
            p.parsed_sect_id()?,
            p.sect_rank.as_deref() == Some("tong_chu"),
        ))
    }) else {
        return err("no_sect", "no_sect");
    };
    if !is_head {
        return err(
            "insufficient_rank",
            "Only the sect head may pin sovereign priorities.",
        );
    }
    let prio = aux_id.or(target_id).unwrap_or("defense").to_owned();
    if let Some(sect) = ctx.db.sects.get_mut(sid) {
        sect.extras
            .insert("sovereign_priority".to_owned(), Value::String(prio.clone()));
    }
    ack(
        "pin_sovereign_priority",
        format!("pinned sovereign priority '{prio}'"),
    )
}

fn op_petition_thien_xu(pid: PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some((sid, rank_ok)) = ctx.db.people.get(pid).and_then(|p| {
        Some((
            p.parsed_sect_id()?,
            matches!(
                p.sect_rank.as_deref(),
                Some("tong_chu" | "truong_lao" | "thai_thuong" | "retired_head")
            ),
        ))
    }) else {
        return err("not_in_sect", "not_in_sect");
    };
    if !rank_ok {
        return err(
            "insufficient_rank",
            "Only elders or the sect head may petition Thiên Xu Tông.",
        );
    }
    let abs_s = ctx.abs_season();
    let last_s = ctx
        .db
        .sects
        .get(sid)
        .and_then(|s| s.extras.get("last_petition_season"))
        .and_then(Value::as_i64)
        .unwrap_or(-999);
    if abs_s - last_s < 4 {
        return err(
            "cooldown",
            format!(
                "Must wait {} more season(s) before petitioning again.",
                4 - (abs_s - last_s)
            ),
        );
    }
    let _ = sim_world::sects::members::change_standing(ctx.db, sid, pid, 2.0, 0.0);
    if let Some(sect) = ctx.db.sects.get_mut(sid) {
        sect.extras
            .insert("last_petition_season".to_owned(), json!(abs_s));
    }
    ack(
        "use_sect_lever_petition_thien_xu",
        "petitioned Thiên Xu Tông".to_owned(),
    )
}

fn op_sect_lever_vassal(
    pid: PersonId,
    target_id: Option<&str>,
    aux_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some((sid, rank_ok)) = ctx.db.people.get(pid).and_then(|p| {
        Some((
            p.parsed_sect_id()?,
            matches!(
                p.sect_rank.as_deref(),
                Some("tong_chu" | "truong_lao" | "thai_thuong" | "retired_head")
            ),
        ))
    }) else {
        return err("not_in_sect", "not_in_sect");
    };
    if !rank_ok {
        return err(
            "insufficient_rank",
            "Only elders or the sect head may manage vassals.",
        );
    }
    let Some(v_sid) = target_id.and_then(parse_sect_id) else {
        return err("unknown_sect", "Invalid vassal sect.");
    };
    let s_str = sid.to_string();
    let is_vassal = ctx
        .db
        .sects
        .get(v_sid)
        .is_some_and(|vs| vs.lord_id.as_deref() == Some(s_str.as_str()));
    if !is_vassal {
        return err("not_vassal", "That sect is not a vassal of your sect.");
    }
    let abs_s = ctx.abs_season();
    let action = aux_id.unwrap_or("reassure");
    let cd_key = format!("last_vassal_{action}_season");
    let last_s = ctx
        .db
        .sects
        .get(v_sid)
        .and_then(|vs| vs.extras.get(&cd_key))
        .and_then(Value::as_i64)
        .unwrap_or(-999);
    if abs_s - last_s < 4 {
        return err(
            "cooldown",
            "This vassal lever is on cooldown until next year.",
        );
    }
    if action == "demand_tribute" {
        let trib = 100.0_f64.min(ctx.db.ledger.balance(&Holder::Sect(v_sid)).max(0.0));
        if trib > 0.0 {
            let _ = ctx.db.ledger.transfer(
                &Holder::Sect(v_sid),
                &Holder::Sect(sid),
                trib,
                &MoneyCause::Moved("vassal_tribute".to_owned()),
            );
        }
        if let Some(vs) = ctx.db.sects.get_mut(v_sid) {
            vs.loyalty = Some((vs.loyalty.unwrap_or(50.0) - 10.0).clamp(0.0, 100.0));
            vs.extras.insert(cd_key, json!(abs_s));
        }
    } else if let Some(vs) = ctx.db.sects.get_mut(v_sid) {
        vs.loyalty = Some((vs.loyalty.unwrap_or(50.0) + 6.0).clamp(0.0, 100.0));
        vs.extras.insert(cd_key, json!(abs_s));
    }
    ack(
        "use_sect_lever_vassal",
        format!("executed {action} on {v_sid}"),
    )
}

pub(super) fn relocate_owned_beasts(
    ctx: &mut ActionCtx<'_>,
    pid: PersonId,
    dest: sim_core::PlaceId,
) {
    let beasts: Vec<PersonId> = ctx
        .db
        .people
        .get(pid)
        .map(|p| {
            p.beasts
                .iter()
                .filter_map(|v| v.as_str().and_then(|s| s.parse::<PersonId>().ok()))
                .collect()
        })
        .unwrap_or_default();
    for bid in beasts {
        if ctx.db.people.get(bid).is_some_and(|b| b.alive) {
            let _ = ctx.db.set_person_location(bid, Some(dest));
        }
    }
}

fn set_person_extra_str(
    ctx: &mut ActionCtx<'_>,
    pid: PersonId,
    key: &str,
    val: &str,
    op: &str,
) -> Reply {
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras
            .insert(key.to_owned(), Value::String(val.to_owned()));
    }
    ack(op, format!("set {key}='{val}'"))
}
