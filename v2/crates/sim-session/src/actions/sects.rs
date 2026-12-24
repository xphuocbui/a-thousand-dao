//! Sect membership, promotion, atonement, diplomacy, succession, shop, levers, and disciples.

use sim_api::Reply;
use sim_world::sects::members::{
    adopt_disciple, apply_sect_lever, atone_sect_expulsion, buy_sect_item, disciple_errand_params,
    join_sect, learn_sect_manual, leave_sect, promote_member, promotion_step_from_gd, standing_key,
    teaching_contrib_cost,
};
use sim_world::sects::succession::{challenge_sect_head, claim_sect_succession};
use sim_world::sects::wars::{DiplomacyAction, diplomacy_action};

use crate::actions::{ActionCtx, ack, err, parse_person_id, parse_sect_id};
use crate::views::resolve_person_id;

pub fn join_sect_cmd(sect_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(sid) = parse_sect_id(sect_id) else {
        return err("unknown_sect", "You cannot join: there is no such sect.");
    };
    let Some(sect_hq) = ctx
        .db
        .sects
        .get(sid)
        .filter(|s| s.status.as_deref() == Some("active"))
        .map(|s| s.hq_place_id.clone())
    else {
        return err("sect_inactive", "You cannot join: this sect is not active.");
    };
    if let Some(p) = ctx.db.people.get(pid) {
        if p.parsed_sect_id().is_some() {
            return err("already_in_sect", "You already belong to a sect.");
        }
        let loc = p.location_id.as_deref().unwrap_or("");
        let at_seat = sect_hq.as_deref() == Some(loc)
            || (!loc.is_empty()
                && sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", loc)
                    .and_then(|lid| ctx.db.places.get(lid))
                    .is_some_and(|pl| {
                        pl.hall_of.as_ref().and_then(serde_json::Value::as_str)
                            == ctx.db.sects.get(sid).map(|s| s.key.as_str())
                    }));
        if sect_hq.is_some() && !at_seat {
            return err(
                "not_at_sect",
                "You must travel to the sect's headquarters or hall to join.",
            );
        }
    }
    match join_sect(ctx.db, sid, pid, "ngoai_mon") {
        Ok(res) if res.ok => ack("join_sect", format!("joined {sect_id}")),
        Ok(res) => err(&res.code, res.detail),
        Err(e) => err("sect_error", e.to_string()),
    }
}

pub fn leave_sect_cmd(ctx: &mut ActionCtx<'_>) -> Reply {
    if !ctx.session.pending_event.is_null() {
        return err("event_waiting", "event_waiting");
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(sid) = ctx.db.people.get(pid).and_then(|p| p.parsed_sect_id()) else {
        return err("not_in_sect", "You belong to no sect.");
    };
    // v1 allows penalty-free voluntary departure (`amicable = true`); desertion/expulsion is separate.
    match leave_sect(ctx.db, sid, pid, true) {
        Ok(res) if res.ok => ack("leave_sect", format!("left {sid}")),
        Ok(res) => err(&res.code, res.detail),
        Err(e) => err("sect_error", e.to_string()),
    }
}

pub fn promote_cmd(target_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    if let Some(pid_s) = target_id {
        let Some(p_req) = parse_person_id(pid_s) else {
            return err("unknown_person", format!("unknown person '{pid_s}'"));
        };
        let Some(self_pid) = resolve_person_id(None, ctx.session, ctx.db) else {
            return err("no_player", "no active character");
        };
        if p_req != self_pid {
            let same_sect_head = ctx.db.people.get(self_pid).is_some_and(|me| {
                me.sect_rank.as_deref() == Some("tong_chu")
                    && me.parsed_sect_id().is_some()
                    && me.parsed_sect_id()
                        == ctx.db.people.get(p_req).and_then(|t| t.parsed_sect_id())
            });
            if !same_sect_head {
                return err("forbidden", "Only a sect head may promote another member.");
            }
        }
    }
    let Some(pid) = resolve_person_id(target_id, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(sid) = ctx.db.people.get(pid).and_then(|p| p.parsed_sect_id()) else {
        return err("not_in_sect", "No promotion yet: you belong to no sect.");
    };
    let cur_rank = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.sect_rank.clone())
        .unwrap_or_else(|| "ngoai_mon".to_owned());
    let step = if let Some(gd) = ctx.game_data {
        promotion_step_from_gd(gd, &cur_rank)
    } else {
        let (next_rank, min_realm, cost_contrib, min_standing) = match cur_rank.as_str() {
            "ngoai_mon" => ("noi_mon", 0, 20.0, 10.0),
            "noi_mon" => ("chan_truyen", 1, 50.0, 25.0),
            "chan_truyen" => ("truong_lao", 2, 100.0, 45.0),
            _ => return err("max_rank", "Already at maximum promotable rank."),
        };
        Some(sim_world::sects::members::PromotionStep {
            next_rank: next_rank.to_owned(),
            min_realm,
            cost_contrib,
            min_standing,
        })
    };
    let Some(st) = step else {
        return err("max_rank", "Already at maximum promotable rank.");
    };
    match promote_member(
        ctx.db,
        sid,
        pid,
        &st.next_rank,
        st.min_realm,
        st.cost_contrib,
        st.min_standing,
    ) {
        Ok(res) if res.ok => ack("sect_promote", format!("promoted to {}", st.next_rank)),
        Ok(res) => err(&res.code, res.detail),
        Err(e) => err("sect_error", e.to_string()),
    }
}

pub fn atone_cmd(sect_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(sid) = parse_sect_id(sect_id) else {
        return err("not_expelled", "not_expelled");
    };
    let key = standing_key(sid, pid);
    let expelled = ctx
        .db
        .standing
        .get(&key)
        .and_then(|s| s.extras.get("expelled_from_sect"))
        .and_then(serde_json::Value::as_bool)
        .unwrap_or(false);
    if !expelled {
        return err("not_expelled", "not_expelled");
    }
    match atone_sect_expulsion(ctx.db, sid, pid, 200.0) {
        Ok(res) if res.ok => ack("atone_sect_expulsion", format!("atoned with {sect_id}")),
        Ok(res) => err(&res.code, res.detail),
        Err(e) => err("sect_error", e.to_string()),
    }
}

pub fn diplomacy_cmd(target_sect_id: &str, action: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let dip = match action {
        "truce" | "propose_truce" => DiplomacyAction::ProposeTruce,
        "rally" | "war" => DiplomacyAction::RallyWarBanner,
        "envoy" | "ally" => DiplomacyAction::SendPactEnvoy,
        _ => return err("unknown_diplomacy_action", "unknown_diplomacy_action"),
    };
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(actor_sid) = ctx.db.people.get(pid).and_then(|p| p.parsed_sect_id()) else {
        return err("not_in_sect", "not_in_sect");
    };
    let Some(target_sid) = parse_sect_id(target_sect_id) else {
        return err("unknown_sect", "unknown target sect");
    };
    if ctx.db.sects.get(target_sid).is_none() {
        return err("unknown_sect", "unknown target sect");
    }
    if diplomacy_action(ctx.db, actor_sid, target_sid, dip) {
        ack("sect_diplomacy", format!("{action} -> {target_sect_id}"))
    } else {
        err("diplomacy_failed", "diplomacy action refused")
    }
}

pub fn challenge_head_cmd(sect_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(sid) = sect_id
        .and_then(parse_sect_id)
        .or_else(|| ctx.db.people.get(pid).and_then(|p| p.parsed_sect_id()))
    else {
        return err("not_in_sect", "not_in_sect");
    };
    match challenge_sect_head(ctx.db, sid, pid, ctx.year, ctx.season) {
        Ok(res) => ack("challenge_sect_head", res.detail),
        Err(e) => err("sect_error", e.to_string()),
    }
}

pub fn claim_succession_cmd(sect_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(sid) = sect_id
        .and_then(parse_sect_id)
        .or_else(|| ctx.db.people.get(pid).and_then(|p| p.parsed_sect_id()))
    else {
        return err("not_in_sect", "not_in_sect");
    };
    match claim_sect_succession(ctx.db, sid, pid, ctx.year, ctx.season) {
        Ok(res) => ack("claim_sect_succession", res.detail),
        Err(e) => err("sect_error", e.to_string()),
    }
}

pub fn buy_item_cmd(item_id: &str, qty: u32, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(sid) = ctx.db.people.get(pid).and_then(|p| p.parsed_sect_id()) else {
        return err("not_in_sect", "not_in_sect");
    };
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let Some(sect_key) = ctx.db.sects.get(sid).map(|s| s.key.clone()) else {
        return err("unknown_sect", "sect missing");
    };
    let q = qty.max(1);
    let taught = gd.sects_teaching.sects.get(&sect_key).is_some_and(|list| {
        list.iter().any(|e| {
            e.get("id").and_then(sim_data::DataVal::as_str) == Some(item_id)
                || e.get("item_id").and_then(sim_data::DataVal::as_str) == Some(item_id)
        })
    });
    let (item_name, item_kind, unit_lt, unit_contrib) =
        if let Some(r) = gd.items_recipes.recipes.get_by_key(item_id) {
            (
                r.name.clone(),
                "pill",
                r.price.max(20.0),
                teaching_contrib_cost(gd, 0),
            )
        } else if let Some(h) = gd.items_herbs.herbs.get_by_key(item_id) {
            (
                h.name.clone(),
                "herb",
                h.base_value.max(10.0),
                teaching_contrib_cost(gd, 0),
            )
        } else if let Some(ci) = gd.combat_items.get_by_key(item_id) {
            (
                ci.name.clone(),
                "artifact",
                50.0,
                teaching_contrib_cost(gd, 1),
            )
        } else if let Some(d) = gd.crafting_diagrams.diagrams.get_by_key(item_id) {
            if !taught {
                return err(
                    "not_in_catalog",
                    format!("'{item_id}' is not offered by this sect."),
                );
            }
            (
                d.name.clone(),
                "diagram_manual",
                60.0,
                teaching_contrib_cost(gd, d.grade as usize),
            )
        } else if let Some(cp) = gd.items_cong_phap.templates.get_by_key(item_id) {
            (
                cp.name.clone(),
                "manual",
                80.0,
                teaching_contrib_cost(gd, 1),
            )
        } else if let Some(t) = gd.crafting_talismans.talismans.get_by_key(item_id) {
            (
                t.name_en.clone(),
                "talisman",
                25.0,
                teaching_contrib_cost(gd, 0),
            )
        } else {
            return err(
                "not_in_catalog",
                format!("Item '{item_id}' is not in the sect treasury catalog."),
            );
        };
    let loc_ok = ctx.db.sects.get(sid).is_some_and(|s| {
        let loc = ctx
            .db
            .people
            .get(pid)
            .and_then(|p| p.location_id.as_deref())
            .unwrap_or("");
        s.hq_place_id.is_none() || s.hq_place_id.as_deref() == Some(loc)
    });
    if !loc_ok {
        return err(
            "not_at_sect",
            "You must be at your sect's headquarters to buy from the treasury.",
        );
    }
    let cost_lt = unit_lt * f64::from(q);
    let cost_contrib = unit_contrib * f64::from(q);
    match buy_sect_item(ctx.db, sid, pid, cost_lt, cost_contrib) {
        Ok(res) if res.ok => {
            if let Some(iid) = sim_core::ItemId::from_u32(ctx.db.alloc_id("items")) {
                ctx.db.upsert_item(
                    iid,
                    sim_data::ItemRecord {
                        id: iid.to_string(),
                        template_id: Some(item_id.to_owned()),
                        name: Some(item_name.clone()),
                        kind: Some(item_kind.to_owned()),
                        owner_id: Some(pid.to_string()),
                        qty: Some(f64::from(q)),
                        value: Some(unit_lt),
                        ..sim_data::ItemRecord::default()
                    },
                );
            }
            ack(
                "sect_buy_item",
                format!("bought {q}x {item_name} ({cost_lt:.0} LT, {cost_contrib:.0} contrib)"),
            )
        }
        Ok(res) => err(&res.code, res.detail),
        Err(e) => err("sect_error", e.to_string()),
    }
}

pub fn learn_manual_cmd(manual_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(sid) = ctx.db.people.get(pid).and_then(|p| p.parsed_sect_id()) else {
        return err("not_in_sect", "not_in_sect");
    };
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let valid_manual = gd.items_cong_phap.templates.get_by_key(manual_id).is_some()
        || gd.combat_arts.get_by_key(manual_id).is_some();
    if !valid_manual {
        return err(
            "manual_not_found",
            format!("Manual '{manual_id}' is not in the Scripture Pavilion."),
        );
    }
    let cost_contrib = teaching_contrib_cost(gd, 1);
    let res = learn_sect_manual(ctx.db, sid, pid, manual_id, cost_contrib);
    if res.ok {
        ack("sect_learn_manual", format!("learned {manual_id}"))
    } else {
        err(&res.code, res.detail)
    }
}

pub fn lever_cmd(lever_id: &str, value: f64, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(sid) = ctx.db.people.get(pid).and_then(|p| p.parsed_sect_id()) else {
        return err("not_in_sect", "not_in_sect");
    };
    let rank_ok = ctx.db.people.get(pid).is_some_and(|p| {
        matches!(
            p.sect_rank.as_deref(),
            Some("tong_chu" | "truong_lao" | "thai_thuong" | "retired_head")
        )
    });
    if !rank_ok {
        return err(
            "insufficient_rank",
            "Only elders or the sect head may pull sect levers.",
        );
    }
    let delta = if value.is_finite() {
        value.round().clamp(-10.0, 10.0) as i64
    } else {
        return err("invalid_value", "lever value must be finite");
    };
    if delta == 0 {
        return err("invalid_value", "lever delta must be non-zero");
    }
    match apply_sect_lever(ctx.db, sid, lever_id, delta) {
        Ok(res) if res.ok => ack("sect_lever", res.detail),
        Ok(res) => err(&res.code, res.detail),
        Err(e) => err("sect_error", e.to_string()),
    }
}

pub fn adopt_disciple_cmd(person_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(target) = parse_person_id(person_id) else {
        return err("unknown_person", format!("unknown person '{person_id}'"));
    };
    let too_old = ctx
        .db
        .people
        .get(target)
        .is_some_and(|p| p.age >= ctx.db.people.get(pid).map_or(0.0, |m| m.age));
    if too_old {
        return err("child_too_old", "child_too_old");
    }
    let res = adopt_disciple(ctx.db, pid, target, ctx.abs_season());
    if res.ok {
        ack("adopt_disciple", format!("adopted {person_id}"))
    } else {
        err(&res.code, res.detail)
    }
}

pub fn dispatch_errand_cmd(disciple_id: &str, errand_kind: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(did) = parse_person_id(disciple_id) else {
        return err("not_disciple", "not_disciple");
    };
    let is_disciple = ctx
        .db
        .tie_by_pair(pid, did)
        .and_then(|tid| ctx.db.ties.get(tid))
        .and_then(|t| t.pin.as_ref())
        .and_then(serde_json::Value::as_object)
        .is_some_and(|pin| pin.contains_key("su_do"));
    if !is_disciple {
        return err("not_disciple", "not_disciple");
    }
    let clean_kind = errand_kind.trim();
    if !matches!(
        clean_kind,
        "patrol"
            | "gather"
            | "herb"
            | "alchemy"
            | "mine"
            | "hunt"
            | "escort"
            | "diplomacy"
            | "trade"
            | "train"
            | "errand"
    ) {
        return err(
            "invalid_errand",
            format!("Unknown disciple errand '{clean_kind}'."),
        );
    }
    let d_realm = ctx.db.people.get(did).map_or(0, |d| d.realm_index);
    let (_, _, seasons) = ctx.game_data.map_or((15.0, 8.0, 2), |gd| {
        disciple_errand_params(gd, d_realm, clean_kind)
    });
    if let Some(d) = ctx.db.people.get_mut(did) {
        d.extras.insert(
            "active_errand".to_owned(),
            serde_json::Value::String(clean_kind.to_owned()),
        );
        d.extras.insert(
            "errand_seasons_left".to_owned(),
            serde_json::Value::Number(seasons.into()),
        );
    }
    ack(
        "dispatch_disciple_errand",
        format!("{disciple_id}: {errand_kind}"),
    )
}
