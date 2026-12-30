//! Sect-related `WorldMiscOp` handlers split from `world_misc.rs`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{ItemId, PersonId};
use sim_data::{DataVal, ItemRecord};
use sim_state::{Holder, MoneyCause};

#[path = "world_misc_sect_levers.rs"]
mod levers;

pub(super) use levers::{op_petition_thien_xu, op_sect_lever_vassal};

use crate::actions::sects::{pavilion_diagram_terms, pick_sect_starter_companion};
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
    if let Err(r) = crate::actions::dao::check_righteous_sect_trade_for_sect(pid, sid, ctx) {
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
    if let Err(r) = crate::actions::dao::check_righteous_sect_trade_for_sect(pid, sid, ctx) {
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
    crate::codex_discovery::note_recipe(ctx.session, ctx.db, diag);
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
    if let Err(r) = crate::actions::dao::check_righteous_sect_trade_for_sect(pid, sid, ctx) {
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
    } else if let Some(gp) = ctx.db.great_projects.get(&raw) {
        let owns_gp = gp.founder_sect_id.as_deref() == Some(sid_s.as_str())
            || sim_state::parse_prefixed_id::<sim_core::ProvinceId>("v", &gp.province_id)
                .and_then(|vid| ctx.db.provinces.get(vid))
                .is_some_and(|pr| {
                    province_owner_sect_id(pr, ctx.db).as_deref() == Some(sid_s.as_str())
                });
        if !owns_gp {
            return err(
                "not_owned",
                format!("Great project '{raw}' does not belong to your sect."),
            );
        }
        (raw.clone(), String::new())
    } else if let Some(track) = focus_track(&raw) {
        (String::new(), track.to_owned())
    } else {
        match validate_sect_work_key(ctx, &sid_s, &raw) {
            Ok(()) => (String::new(), normalize_sect_work_key(&raw)),
            Err((code, msg)) => return err(code, msg),
        }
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

/// Normalizes `<province>:<kind>:<idx>` (or `|`-delimited variants) to `<province>:<kind>`
/// so persisted `pinned_work_key` always matches `sim_world::sects::works::matches_pinned_work` (`T-066`).
fn normalize_sect_work_key(raw: &str) -> String {
    let trimmed = raw.trim();
    let parts: Vec<&str> = trimmed.split([':', '|']).collect();
    match parts.as_slice() {
        [prov, kind, idx] if idx.parse::<usize>().is_ok() => format!("{prov}:{kind}"),
        [prov, kind] if trimmed.contains('|') => format!("{prov}:{kind}"),
        _ => trimmed.to_owned(),
    }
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

/// Validates keys `matches_pinned_work` can match: a track, a bare building kind,
/// `<province>:<kind>`, or `<province>:<kind>:<idx>` (rejecting aggregate `works:<sid>` and
/// foreign provinces not owned by `sid_s`; `RC-W4R3-09`).
fn validate_sect_work_key(
    ctx: &ActionCtx<'_>,
    sid_s: &str,
    key: &str,
) -> Result<(), (&'static str, String)> {
    let is_kind = |k: &str| {
        ctx.game_data
            .is_some_and(|gd| gd.province_buildings.kinds.contains_key(&k.to_owned()))
            || matches!(
                k,
                "hall" | "array" | "market" | "mine" | "farm" | "academy" | "wall" | "pavilion"
            )
    };
    if sim_world::sects::economy::SECT_TRACKS.contains(&key) || is_kind(key) {
        return Ok(());
    }
    let parts: Vec<&str> = key.split([':', '|']).collect();
    let (prov_s, kind) = match parts.as_slice() {
        [prov, kind] if is_kind(kind) => (*prov, *kind),
        [prov, kind, idx] if idx.parse::<usize>().is_ok() && is_kind(kind) => (*prov, *kind),
        _ => {
            return Err((
                "invalid_priority",
                format!("'{key}' is neither a great project nor a sect work."),
            ));
        }
    };
    let Some(pr) = sim_state::parse_prefixed_id::<sim_core::ProvinceId>("v", prov_s)
        .and_then(|v| ctx.db.provinces.get(v))
    else {
        return Err((
            "invalid_priority",
            format!("Unknown province '{prov_s}' for work '{kind}'."),
        ));
    };
    if province_owner_sect_id(pr, ctx.db).as_deref() != Some(sid_s) {
        return Err((
            "not_owned",
            format!("Province '{prov_s}' is not controlled by your sect."),
        ));
    }
    Ok(())
}

fn province_owner_sect_id(
    prov: &sim_data::ProvinceRecord,
    db: &sim_state::WorldDb,
) -> Option<String> {
    let seat = prov
        .seat_place
        .as_deref()
        .and_then(|s| sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", s))
        .and_then(|id| db.places.get(id));
    let reg = prov
        .region_id
        .parse()
        .ok()
        .and_then(|rid| db.regions.get(rid));
    let str_opt = |v: Option<&Value>| {
        v.and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    };
    seat.and_then(|p| str_opt(p.holder.as_ref()))
        .or_else(|| seat.and_then(|p| str_opt(p.territory.as_ref())))
        .or_else(|| seat.and_then(|p| p.sect_id.clone().filter(|s| !s.is_empty())))
        .or_else(|| reg.and_then(|r| str_opt(r.holder.as_ref())))
}
