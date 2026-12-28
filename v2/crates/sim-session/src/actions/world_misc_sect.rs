//! Sect-related `WorldMiscOp` handlers split from `world_misc.rs`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{ItemId, PersonId};
use sim_data::{DataVal, ItemRecord};
use sim_state::{Holder, MoneyCause};

use crate::actions::sects::{
    compute_treasury_copay_lt, pavilion_diagram_terms, pick_sect_starter_companion,
    player_diplo_costs,
};
use crate::actions::{ActionCtx, ack, err, parse_sect_id};

/// Enforces non-expelled & non-hostile standing (`> -30.0`, matching `sects_shop.rs`, `RC5A-P1-10`).
fn check_member_standing_ok(
    ctx: &ActionCtx<'_>,
    sid: sim_core::SectId,
    pid: PersonId,
) -> Result<(), Box<Reply>> {
    let key = sim_world::sects::members::standing_key(sid, pid);
    if let Some(st) = ctx.db.standing.get(&key) {
        if st
            .extras
            .get("expelled_from_sect")
            .and_then(Value::as_bool)
            .unwrap_or(false)
        {
            return Err(Box::new(err(
                "expelled",
                "You are expelled from this sect and must atone first.",
            )));
        }
        if st.standing <= -30.0 {
            return Err(Box::new(err(
                "hostile_standing",
                "Your standing is too hostile to access sect services.",
            )));
        }
    }
    Ok(())
}

pub(super) fn op_buy_sect_starter_companion(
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
    let Some((my_sid, my_loc, hq_ok)) = ctx.db.people.get(pid).map(|p| {
        let hq = ctx.db.sects.get(sid).and_then(|s| s.hq_place_id.as_deref());
        let loc = p.location_id.as_deref().unwrap_or("");
        (
            p.parsed_sect_id(),
            loc.to_owned(),
            hq.is_none() || hq == Some(loc),
        )
    }) else {
        return err("no_player", "character missing");
    };
    if my_sid != Some(sid) {
        return err(
            "not_member",
            "You must belong to this sect to claim its starter companion.",
        );
    }
    if let Err(r) = check_member_standing_ok(ctx, sid, pid) {
        return *r;
    }
    if !hq_ok && !my_loc.is_empty() {
        return err(
            "not_at_sect",
            "Visit your sect's headquarters to claim a starter companion.",
        );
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
    let bh_cfg = ctx
        .game_data
        .and_then(|gd| gd.sects_members.config.get("beast_hall"));
    let min_standing = bh_cfg
        .and_then(|c| c.get("min_standing"))
        .and_then(DataVal::as_f64)
        .unwrap_or(10.0);
    let skey = sim_world::sects::members::standing_key(sid, pid);
    let cur_standing = ctx.db.standing.get(&skey).map_or(0.0, |s| s.standing);
    if cur_standing + 1e-9 < min_standing {
        return err(
            "insufficient_standing",
            format!("Beast Hall requires standing >= {min_standing:.0} (have {cur_standing:.0})."),
        );
    }
    let cost = bh_cfg
        .and_then(|c| c.get("price_lt").or_else(|| c.get("cost_lt")))
        .and_then(DataVal::as_f64)
        .unwrap_or(144.0)
        .max(1.0);
    let payer = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&payer) < cost {
        return err(
            "insufficient_stones",
            format!("Need {cost:.0} LT for starter companion."),
        );
    }
    if !crate::actions::can_alloc_table_ids(ctx.db, "items", 1) {
        return err("alloc_failed", "item ID allocation failed");
    }
    if let Err(e) = ctx.db.ledger.transfer(
        &payer,
        &Holder::Sect(sid),
        cost,
        &MoneyCause::Moved("starter_companion".to_owned()),
    ) {
        return err("ledger_error", e.to_string());
    }
    let (pick_id, pick_name, pick_elem) = pick_sect_starter_companion(ctx, sid, kind);
    if let Some(iid) = ItemId::from_u32(ctx.db.alloc_id("items")) {
        let mut rec = ItemRecord {
            id: iid.to_string(),
            template_id: Some(pick_id.clone()),
            name: Some(pick_name),
            kind: Some(kind.to_owned()),
            owner_id: Some(pid.to_string()),
            qty: Some(1.0),
            tier: Some(0),
            realm_index: Some(0),
            grade: Some(0),
            element: (!pick_elem.is_empty()).then_some(pick_elem),
            value: Some(cost),
            ..ItemRecord::default()
        };
        if kind == "insect_brood" {
            rec.species_id = Some(pick_id);
        } else {
            rec.family_id = Some(pick_id);
        }
        ctx.db.upsert_item(iid, rec);
    }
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

pub(super) fn op_learn_sect_diagram(
    pid: PersonId,
    target_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let Some((sid, sect_key, at_hq, realm_idx, rank, skill_lv, already)) =
        ctx.db.people.get(pid).and_then(|p| {
            let sid = p.parsed_sect_id()?;
            let sect = ctx.db.sects.get(sid)?;
            let sk = sect.key.clone();
            let loc = p.location_id.as_deref().unwrap_or("");
            let at_hq = sect.hq_place_id.is_none() || sect.hq_place_id.as_deref() == Some(loc);
            let diag = target_id.map(str::trim).unwrap_or("");
            let has = p.known_diagrams.iter().any(|v| {
                v.as_str() == Some(diag) || v.get("id").and_then(Value::as_str) == Some(diag)
            });
            let tp = p
                .skills
                .as_ref()
                .and_then(|m| m.get("tran_phap"))
                .map_or(0, |s| s.level);
            Some((
                sid,
                sk,
                at_hq,
                p.realm_index,
                p.sect_rank.clone().unwrap_or_default(),
                tp,
                has,
            ))
        })
    else {
        return err("no_sect", "Join a sect to learn its formations.");
    };
    if let Err(r) = check_member_standing_ok(ctx, sid, pid) {
        return *r;
    }
    if !at_hq {
        return err(
            "not_at_sect",
            "Visit your sect's headquarters to study in the Scripture Pavilion.",
        );
    }
    let diag = target_id.map(str::trim).unwrap_or("");
    // RC14-5A-09 (`IC-W14-M2-04`): If a Pavilion Công Pháp manual ID is passed here, route via
    // unified `learn_manual_cmd` (`pavilion_manual_terms`) so standing & 4800 CP apply identically.
    if !diag.is_empty()
        && sim_world::sects::members::pavilion_manual_terms(gd, &sect_key, diag).is_some()
    {
        return crate::actions::sects::learn_manual_cmd(diag, ctx);
    }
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
    let Some(terms) = pavilion_diagram_terms(gd, &sect_key, diag) else {
        return err("not_taught", "Your sect does not teach that formation.");
    };
    if sim_world::sects::members::rank_order(&rank)
        < sim_world::sects::members::rank_order(&terms.req_rank)
    {
        return err(
            "rank_too_low",
            format!("Taught to {} and above.", terms.req_rank),
        );
    }
    let key = sim_world::sects::members::standing_key(sid, pid);
    let (have_standing, have_cp) = ctx
        .db
        .standing
        .get(&key)
        .map_or((0.0, 0.0), |s| (s.standing, s.contribution));
    if have_standing + 1e-9 < terms.req_standing {
        return err(
            "insufficient_standing",
            format!(
                "Requires standing {:.0} (have {have_standing:.0}).",
                terms.req_standing
            ),
        );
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
    let cost_cp = terms.contrib_cost;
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

pub(super) fn op_pin_sovereign_priority(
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
    if let Err(r) = check_member_standing_ok(ctx, sid, pid) {
        return *r;
    }
    let sid_s = sid.to_string();
    let raw = aux_id
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| target_id.map(str::trim).filter(|s| *s != sid_s))
        .unwrap_or("")
        .to_owned();
    let (wonder, work) = if raw.is_empty() || matches!(raw.as_str(), "balanced" | "diplomacy") {
        (String::new(), String::new())
    } else if ctx.db.great_projects.contains_key(&raw) {
        (raw.clone(), String::new())
    } else if let Some(track) = focus_track(&raw) {
        (String::new(), track.to_owned())
    } else if is_sect_work_key(ctx, &raw) {
        (String::new(), raw.clone())
    } else {
        return err(
            "invalid_priority",
            format!("'{raw}' is neither a great project nor a sect work."),
        );
    };
    let abs_s = ctx.abs_season();
    if let Some(sect) = ctx.db.sects.get_mut(sid) {
        sect.extras.shift_remove("sovereign_priority");
        for (key, val) in [("pinned_wonder_id", &wonder), ("pinned_work_key", &work)] {
            if val.is_empty() {
                sect.extras.shift_remove(key);
            } else {
                sect.extras
                    .insert(key.to_owned(), Value::String(val.clone()));
            }
        }
        sect.extras
            .insert("pinned_priority_season".to_owned(), json!(abs_s));
    }
    ack(
        "pin_sovereign_priority",
        if wonder.is_empty() && work.is_empty() {
            "cleared the sovereign priority".to_owned()
        } else {
            format!("pinned sovereign priority '{raw}'")
        },
    )
}

/// Sect work track behind each focus word the sect window offers.
fn focus_track(word: &str) -> Option<&'static str> {
    match word {
        "defense" | "war" => Some("military"),
        "expansion" => Some("holdings"),
        "economy" | "treasury" => Some("trade"),
        "cultivation" | "recruitment" => Some("institutions"),
        _ => None,
    }
}

/// Keys `matches_pinned_work` can match: a track, `works:<sect>`, a building kind,
/// `<province>:<kind>`, or `<province>:<kind>:<idx>`.
fn is_sect_work_key(ctx: &ActionCtx<'_>, key: &str) -> bool {
    let is_kind = |k: &str| {
        ctx.game_data
            .is_some_and(|gd| gd.province_buildings.kinds.contains_key(&k.to_owned()))
            || matches!(k, "hall" | "array" | "market" | "mine" | "farm" | "academy" | "wall" | "pavilion")
    };
    if sim_world::sects::economy::SECT_TRACKS.contains(&key) || is_kind(key) {
        return true;
    }
    if let Some(rest) = key.strip_prefix("works:") {
        return !rest.is_empty() && parse_sect_id(rest).is_some_and(|s| ctx.db.sects.get(s).is_some());
    }
    let parts: Vec<&str> = key.split([':', '|']).collect();
    match parts.as_slice() {
        [prov, kind] => {
            is_kind(kind)
                && sim_state::parse_prefixed_id::<sim_core::ProvinceId>("v", prov)
                    .is_some_and(|v| ctx.db.provinces.get(v).is_some())
        }
        [prov, kind, idx] => {
            idx.parse::<usize>().is_ok()
                && is_kind(kind)
                && sim_state::parse_prefixed_id::<sim_core::ProvinceId>("v", prov)
                    .is_some_and(|v| ctx.db.provinces.get(v).is_some())
        }
        _ => false,
    }
}

fn require_elder_member(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    rank_err: &str,
) -> Result<(sim_core::SectId, String, i64), Box<Reply>> {
    let Some((sid, rank, realm)) = ctx.db.people.get(pid).and_then(|p| {
        Some((
            p.parsed_sect_id()?,
            p.sect_rank.clone().unwrap_or_default(),
            p.realm_index,
        ))
    }) else {
        return Err(Box::new(err("not_in_sect", "not_in_sect")));
    };
    if !matches!(
        rank.as_str(),
        "tong_chu" | "truong_lao" | "thai_thuong" | "retired_head"
    ) {
        return Err(Box::new(err("insufficient_rank", rank_err)));
    }
    check_member_standing_ok(ctx, sid, pid)?;
    Ok((sid, rank, realm))
}

fn shift_sect_attitude(db: &mut sim_state::WorldDb, sid: sim_core::SectId, key: &str, delta: f64) {
    if let Some(rec) = db.sects.get_mut(sid) {
        let mut att = rec
            .attitude
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        let cur = att.get(key).and_then(Value::as_f64).unwrap_or(0.0);
        att.insert(key.to_owned(), json!((cur + delta).clamp(-100.0, 100.0)));
        rec.attitude = Some(Value::Object(att));
    }
}

struct CopayPayReq<'a> {
    pid: PersonId,
    sid: sim_core::SectId,
    recipient_sid: sim_core::SectId,
    actor_rank: &'a str,
    stone_cost: f64,
    use_treasury_copay: bool,
    cause_tag: &'a str,
}

fn pay_sect_lever_with_copay(
    ctx: &mut ActionCtx<'_>,
    req: &CopayPayReq<'_>,
) -> Result<(f64, f64), Box<Reply>> {
    let payer = ctx.holder_of(req.pid);
    let copay_lt = if req.use_treasury_copay && req.stone_cost > 0.0 {
        compute_treasury_copay_lt(ctx, req.sid, req.actor_rank, req.stone_cost)
            .map_err(|(c, m)| Box::new(err(c, m)))?
    } else {
        0.0
    };
    let player_need = (req.stone_cost - copay_lt).max(0.0);
    if ctx.db.ledger.balance(&payer) + 1e-9 < player_need {
        return Err(Box::new(err("insufficient_stones", format!("Requires {player_need:.0} LT."))));
    }
    if copay_lt > 0.0 {
        let c = MoneyCause::Moved("sect_treasury_copay".to_owned());
        ctx.db.ledger.transfer(&Holder::Sect(req.sid), &Holder::Sect(req.recipient_sid), copay_lt, &c)
            .map_err(|e| Box::new(err("ledger_error", e.to_string())))?;
    }
    if player_need > 0.0 {
        let c = MoneyCause::Moved(req.cause_tag.to_owned());
        ctx.db.ledger.transfer(&payer, &Holder::Sect(req.recipient_sid), player_need, &c)
            .map_err(|e| Box::new(err("ledger_error", e.to_string())))?;
    }
    if copay_lt > 0.0 && let Some(sect) = ctx.db.sects.get_mut(req.sid) {
        sect.extras.insert("last_treasury_copay_year".to_owned(), json!(ctx.year));
    }
    Ok((player_need, copay_lt))
}

pub(super) fn op_petition_thien_xu(
    pid: PersonId,
    aggressor_opt: Option<&str>,
    use_treasury_copay: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let (sid, actor_rank, actor_realm) = match require_elder_member(
        ctx,
        pid,
        "Only elders or the sect head may petition Thiên Xu Tông.",
    ) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    if ctx.db.sects.get(sid).is_some_and(|s| s.key == "thien_xu") {
        return err("invalid_petition", "Thiên Xu Tông cannot petition itself.");
    }
    let Some(target_sid) = aggressor_opt
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .and_then(parse_sect_id)
    else {
        return err(
            "no_target",
            "Specify an active Great Sect to petition against.",
        );
    };
    let (t_key, t_active, t_kind, t_br) =
        ctx.db
            .sects
            .get(target_sid)
            .map_or((String::new(), false, String::new(), 0.0), |s| {
                (
                    s.key.clone(),
                    s.status.as_deref().unwrap_or("active") == "active",
                    s.kind.clone().unwrap_or_default(),
                    s.compact_breach
                        .or_else(|| s.extras.get("compact_breach").and_then(Value::as_f64))
                        .unwrap_or(0.0),
                )
            });
    if !t_active || target_sid == sid || t_key == "thien_xu" || t_key.is_empty() {
        return err(
            "invalid_target",
            "Petition target must be another active aggressor sect.",
        );
    }
    if t_kind != "great" {
        return err(
            "not_great_sect",
            "Thiên Xu Tông only enforces the Great Compact against Great Sects.",
        );
    }
    let Some(keeper_sid) = ctx
        .db
        .sects
        .iter()
        .find(|(_, s)| s.key == "thien_xu" && s.status.as_deref().unwrap_or("active") == "active")
        .map(|(id, _)| id)
    else {
        return err(
            "no_compact_keeper",
            "Thiên Xu Tông is not active to hear your petition.",
        );
    };
    let (t_str, k_str) = (target_sid.to_string(), keeper_sid.to_string());
    let at_war = ctx.db.sects.get(keeper_sid).is_some_and(|k| {
        k.relation
            .as_ref()
            .and_then(|r| r.get(&t_str))
            .and_then(Value::as_str)
            == Some("war")
    }) || ctx.db.sects.get(target_sid).is_some_and(|t| {
        t.relation
            .as_ref()
            .and_then(|r| r.get(&k_str))
            .and_then(Value::as_str)
            == Some("war")
    });
    if at_war {
        return err(
            "already_at_war",
            "Thiên Xu Tông is already at war with that sect.",
        );
    }
    if ctx.db.sects.get(keeper_sid).is_some_and(|k| {
        k.truce
            .as_ref()
            .and_then(|m| m.get(&t_str))
            .and_then(Value::as_i64)
            .is_some_and(|rem| rem > 0)
    }) {
        return err(
            "under_truce",
            "Thiên Xu Tông currently holds a truce with that sect.",
        );
    }
    let pc = ctx.game_data.and_then(|gd| gd.sects_members.config.get("politics")?.get("player_diplomacy")?.get("levers")?.get("petition_thien_xu"));
    let min_breach = pc.and_then(|c| c.get("min_target_breach")).and_then(DataVal::as_f64).unwrap_or(1.5);
    let breach_boost = pc.and_then(|c| c.get("breach_boost")).and_then(DataVal::as_f64).unwrap_or(0.75);
    let att_pen = pc.and_then(|c| c.get("attitude_penalty")).and_then(DataVal::as_f64).unwrap_or(-10.0);
    if t_br + 1e-9 < min_breach {
        return err("insufficient_breach", format!("Target compact breach ({t_br:.2}) is below {min_breach:.2}."));
    }
    let costs = player_diplo_costs(ctx.game_data, "petition_thien_xu", actor_realm, &actor_rank);
    let abs_s = ctx.abs_season();
    let last_s = ctx.db.sects.get(sid).and_then(|s| s.extras.get("last_petition_season")).and_then(Value::as_i64).unwrap_or(-999);
    if abs_s - last_s < costs.cooldown_seasons {
        return err("cooldown", format!("Must wait {} more season(s) before petitioning again.", costs.cooldown_seasons - (abs_s - last_s)));
    }
    let skey = sim_world::sects::members::standing_key(sid, pid);
    let have_cp = ctx.db.standing.get(&skey).map_or(0.0, |s| s.contribution);
    if have_cp + 1e-9 < costs.contrib_cost {
        return err("insufficient_contribution", format!("Petitioning Thiên Xu Tông requires {:.0} contribution.", costs.contrib_cost));
    }
    if let Err(r) = pay_sect_lever_with_copay(ctx, &CopayPayReq { pid, sid, recipient_sid: keeper_sid, actor_rank: &actor_rank, stone_cost: costs.stone_cost, use_treasury_copay, cause_tag: "petition_thien_xu" }) {
        return *r;
    }
    if costs.contrib_cost > 0.0
        && let Some(st) = ctx.db.standing.get_mut(&skey)
    {
        st.contribution = (st.contribution - costs.contrib_cost).max(0.0);
    }
    let new_br = t_br + breach_boost;
    let s_str = sid.to_string();
    if let Some(trec) = ctx.db.sects.get_mut(target_sid) {
        trec.compact_breach = Some(new_br);
        trec.extras.shift_remove("compact_breach");
        trec.extras.insert(
            "compact_petitioned_by".to_owned(),
            Value::String(s_str.clone()),
        );
        trec.extras
            .insert("compact_petition_season".to_owned(), json!(abs_s));
    }
    shift_sect_attitude(ctx.db, target_sid, &s_str, att_pen);
    shift_sect_attitude(ctx.db, keeper_sid, &t_str, att_pen);
    let _ = sim_world::sects::members::change_standing(ctx.db, sid, pid, 2.0, 0.0);
    if let Some(sect) = ctx.db.sects.get_mut(sid) {
        sect.extras
            .insert("last_petition_season".to_owned(), json!(abs_s));
    }
    ack(
        "use_sect_lever_petition_thien_xu",
        format!("petitioned Thiên Xu Tông against {target_sid} (breach {t_br:.2} -> {new_br:.2})"),
    )
}

pub(super) fn op_sect_lever_vassal(
    pid: PersonId,
    target_id: Option<&str>,
    aux_id: Option<&str>,
    use_treasury_copay: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let (sid, actor_rank, actor_realm) =
        match require_elder_member(ctx, pid, "Only elders or the sect head may manage vassals.") {
            Ok(v) => v,
            Err(r) => return *r,
        };
    let Some(v_sid) = target_id.and_then(parse_sect_id) else {
        return err("unknown_sect", "Invalid vassal sect.");
    };
    let s_str = sid.to_string();
    if !ctx.db.sects.get(v_sid).is_some_and(|vs| {
        vs.status.as_deref() == Some("active") && vs.lord_id.as_deref() == Some(s_str.as_str())
    }) {
        return err("not_vassal", "That sect is not a vassal of your sect.");
    }
    let abs_s = ctx.abs_season();
    let action = match aux_id.unwrap_or("reassure").trim() {
        "reassure" | "soothe" => "reassure",
        "demand_tribute" | "press" => "demand_tribute",
        other => {
            return err(
                "invalid_action",
                format!(
                    "Vassal lever must be 'reassure'/'soothe' or 'demand_tribute'/'press' (got '{other}')."
                ),
            );
        }
    };
    let vc = ctx.game_data.and_then(|gd| {
        gd.sects_members
            .config
            .get("politics")?
            .get("player_diplomacy")?
            .get("levers")?
            .get("vassal_decree")
    });
    let soothe_gain = vc
        .and_then(|c| c.get("soothe_loyalty_gain"))
        .and_then(DataVal::as_f64)
        .unwrap_or(15.0);
    let press_loss = vc
        .and_then(|c| c.get("press_loyalty_loss"))
        .and_then(DataVal::as_f64)
        .unwrap_or(15.0);
    let press_frac = vc
        .and_then(|c| c.get("press_tribute_frac"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.15)
        .clamp(0.01, 0.5);
    let press_max = vc
        .and_then(|c| c.get("press_tribute_max"))
        .and_then(DataVal::as_f64)
        .unwrap_or(2500.0)
        .max(0.0);
    let costs = player_diplo_costs(ctx.game_data, "vassal_decree", actor_realm, &actor_rank);
    let cd_key = "last_vassal_decree_season".to_owned();
    let last_v = ctx.db.sects.get(v_sid).and_then(|vs| vs.extras.get(&cd_key)).and_then(Value::as_i64).unwrap_or(-999);
    let last_lord = ctx.db.sects.get(sid).and_then(|ls| ls.extras.get(&cd_key)).and_then(Value::as_i64).unwrap_or(-999);
    if abs_s - last_v.max(last_lord) < costs.cooldown_seasons {
        return err("cooldown", "This vassal lever is on cooldown until next year.");
    }
    let msg = if action == "demand_tribute" {
        let trib = (ctx.db.ledger.balance(&Holder::Sect(v_sid)).max(0.0) * press_frac).min(press_max).floor();
        if trib <= 0.0 {
            return err("empty_treasury", "Vassal sect treasury has no spirit stones.");
        }
        let cause = MoneyCause::Moved("vassal_tribute".to_owned());
        if let Err(e) = ctx.db.ledger.transfer(&Holder::Sect(v_sid), &Holder::Sect(sid), trib, &cause) {
            return err("ledger_error", e.to_string());
        }
        if let Some(vs) = ctx.db.sects.get_mut(v_sid) {
            vs.loyalty = Some((vs.loyalty.unwrap_or(50.0) - press_loss).clamp(0.0, 100.0));
            vs.extras.insert(cd_key.clone(), json!(abs_s));
        }
        format!("extracted {trib:.0} LT tribute from {v_sid}")
    } else {
        let skey = sim_world::sects::members::standing_key(sid, pid);
        let have_cp = ctx.db.standing.get(&skey).map_or(0.0, |s| s.contribution);
        if have_cp + 1e-9 < costs.contrib_cost {
            return err("insufficient_contribution", format!("Soothing a vassal requires {:.0} contribution (have {have_cp:.0}).", costs.contrib_cost));
        }
        let (player_need, copay_lt) = match pay_sect_lever_with_copay(ctx, &CopayPayReq { pid, sid, recipient_sid: v_sid, actor_rank: &actor_rank, stone_cost: costs.stone_cost, use_treasury_copay, cause_tag: "vassal_decree_soothe" }) {
            Ok(v) => v,
            Err(r) => return *r,
        };
        if costs.contrib_cost > 0.0 && let Some(st) = ctx.db.standing.get_mut(&skey) {
            st.contribution = (st.contribution - costs.contrib_cost).max(0.0);
        }
        if let Some(vs) = ctx.db.sects.get_mut(v_sid) {
            vs.loyalty = Some((vs.loyalty.unwrap_or(50.0) + soothe_gain).clamp(0.0, 100.0));
            vs.extras.insert(cd_key.clone(), json!(abs_s));
        }
        format!("reassured {v_sid} (paid {player_need:.0} LT, copay {copay_lt:.0} LT, {:.0} contrib)", costs.contrib_cost)
    };
    if let Some(ls) = ctx.db.sects.get_mut(sid) {
        ls.extras.insert(cd_key, json!(abs_s));
    }
    ack("use_sect_lever_vassal", msg)
}
