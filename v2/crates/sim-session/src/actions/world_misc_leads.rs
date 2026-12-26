//! Set-rumour lead tracing (`RC15-5A-23`; `discovery.gd:757-1020`).

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::PersonId;
use sim_data::{DataVal, ItemRecord};
use sim_state::{Holder, MoneyCause};

use crate::actions::{
    ActionCtx, ack, check_season_budget, commit_season_budget, err, parse_person_id,
    parse_place_id, parse_sect_id,
};

use super::super::world_misc_auction::resolve_local_market_key;

/// Where a missing set piece was last heard of.
#[derive(Default)]
struct SetLead {
    kind: &'static str,
    piece: String,
    region_id: String,
    venue_place_id: String,
    auction_id: String,
    holder_kind: &'static str,
}

fn named_id_of(it: &ItemRecord) -> &str {
    it.named
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| it.template_id.as_deref().filter(|s| !s.is_empty()))
        .or_else(|| it.template.as_ref().and_then(Value::as_str))
        .unwrap_or("")
}

fn is_intact(it: &ItemRecord) -> bool {
    it.lost != Some(true)
        && it.extras.get("destroyed").and_then(Value::as_bool) != Some(true)
        && it.extras.get("destroyed_year").is_none_or(Value::is_null)
}

fn auction_lead(ctx: &ActionCtx<'_>, missing: &[String]) -> Option<SetLead> {
    for (_, auc) in ctx.db.auctions.iter() {
        if !matches!(auc.status.as_str(), "announced" | "open") {
            continue;
        }
        for lot in &auc.lots {
            let live = lot
                .get("item_id")
                .and_then(Value::as_str)
                .and_then(crate::actions::parse_item_id)
                .and_then(|iid| ctx.db.items.get(iid))
                .map(named_id_of)
                .unwrap_or("");
            let named = [
                live,
                lot.get("item")
                    .and_then(|i| i.get("named").or_else(|| i.get("template_id")))
                    .and_then(Value::as_str)
                    .unwrap_or(""),
                lot.get("named")
                    .or_else(|| lot.get("named_id"))
                    .and_then(Value::as_str)
                    .unwrap_or(""),
            ]
            .into_iter()
            .find(|s| !s.is_empty())
            .unwrap_or("");
            if missing.iter().any(|m| m == named) {
                return Some(SetLead {
                    kind: "auction",
                    piece: named.to_owned(),
                    region_id: auc.region_id.clone(),
                    venue_place_id: auc.place_id.clone(),
                    auction_id: auc.id.clone(),
                    holder_kind: "",
                });
            }
        }
    }
    None
}

/// A lead names only the region of the holder, never the exact place (no free tracking).
fn holder_lead(ctx: &ActionCtx<'_>, player: &str, missing: &[String]) -> Option<SetLead> {
    let region_of_place = |s: &str| {
        parse_place_id(s)
            .and_then(|l| ctx.db.places.get(l))
            .and_then(|pl| pl.region_id.clone())
    };
    for (_, it) in ctx.db.items.iter() {
        let named = named_id_of(it);
        let owner = it.owner_id.as_deref().unwrap_or("");
        if owner.is_empty()
            || owner == player
            || !is_intact(it)
            || !missing.iter().any(|m| m == named)
        {
            continue;
        }
        let (kind, holder_kind, region) =
            if let Some(h) = parse_person_id(owner).and_then(|p| ctx.db.people.get(p)) {
                if !h.alive {
                    continue;
                }
                (
                    "holder_region",
                    "cultivator",
                    h.location_id.as_deref().and_then(region_of_place),
                )
            } else if let Some(s) = parse_sect_id(owner).and_then(|s| ctx.db.sects.get(s)) {
                (
                    "holder_region",
                    "sect_vault",
                    s.hq_place_id.as_deref().and_then(region_of_place),
                )
            } else if parse_place_id(owner).is_some_and(|l| ctx.db.places.get(l).is_some()) {
                ("region_rumor", "site", region_of_place(owner))
            } else {
                continue;
            };
        if let Some(region_id) = region.filter(|r| !r.is_empty()) {
            return Some(SetLead {
                kind,
                piece: named.to_owned(),
                region_id,
                holder_kind,
                ..SetLead::default()
            });
        }
    }
    None
}

fn market_lead(ctx: &ActionCtx<'_>, missing: &[String]) -> Option<SetLead> {
    let mut best: Option<(bool, &sim_data::PlaceRecord)> = None;
    for (_, pl) in ctx.db.places.iter() {
        if pl.hidden == Some(true) {
            continue;
        }
        let kind = pl
            .kind
            .as_deref()
            .or(pl.place_type.as_deref())
            .unwrap_or("");
        let black = matches!(kind, "black_market" | "hac_thi") || pl.name.contains("Hắc Thị");
        if !black && !matches!(kind, "market" | "city" | "great_seat") {
            continue;
        }
        if best.is_none_or(|(b, _)| black && !b) {
            best = Some((black, pl));
        }
    }
    let (black, pl) = best?;
    Some(SetLead {
        kind: if black {
            "black_market"
        } else {
            "market_rumor"
        },
        piece: missing.first()?.clone(),
        region_id: pl.region_id.clone().unwrap_or_default(),
        venue_place_id: pl.id.clone(),
        ..SetLead::default()
    })
}

fn discovery_cfg(ctx: &ActionCtx<'_>, key: &str, fallback: f64) -> f64 {
    ctx.game_data
        .and_then(|gd| gd.session_actions.sections.get("discovery"))
        .and_then(|d| d.get(key))
        .and_then(DataVal::as_f64)
        .unwrap_or(fallback)
        .max(0.0)
}

/// Buys a lead on a missing piece of a named set. Nothing is charged when no lead exists.
pub(in crate::actions::world_misc) fn op_track_set_rumor(
    pid: PersonId,
    target_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let set_id = target_id.map(str::trim).unwrap_or("");
    let Some((set_name, pieces)) = ctx
        .game_data
        .and_then(|gd| gd.items_sets.sets.get_by_key(set_id))
        .filter(|s| s.pieces.len() >= 2)
        .map(|s| (s.name.clone(), s.pieces.clone()))
    else {
        return err("unknown_set", "unknown_set");
    };
    let p_str = pid.to_string();
    let held: Vec<String> = ctx
        .db
        .items_by_owner(&p_str)
        .iter()
        .filter_map(|&iid| ctx.db.items.get(iid))
        .filter(|it| is_intact(it))
        .map(|it| named_id_of(it).to_owned())
        .collect();
    let missing: Vec<String> = pieces
        .into_iter()
        .filter(|p| !held.iter().any(|h| h == p))
        .collect();
    if missing.is_empty() {
        return err(
            "set_already_complete",
            format!("You already possess every piece of {set_name}."),
        );
    }
    let Some(lead) = auction_lead(ctx, &missing)
        .or_else(|| holder_lead(ctx, &p_str, &missing))
        .or_else(|| market_lead(ctx, &missing))
    else {
        return err(
            "no_lead",
            format!("Nobody here knows anything of {set_name}."),
        );
    };
    let lt_cost = discovery_cfg(ctx, "set_rumor_lt_cost", 10.0);
    let season_cost = discovery_cfg(ctx, "set_rumor_season_cost", 0.15);
    let next_season = match check_season_budget(ctx, pid, season_cost) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    if lt_cost > 0.0 {
        let payer = ctx.holder_of(pid);
        if ctx.db.ledger.balance(&payer) < lt_cost {
            return err(
                "insufficient_stones",
                format!("Tracking a set rumor requires {lt_cost:.0} LT."),
            );
        }
        let paid = if let Some(mk) = resolve_local_market_key(ctx, pid, None) {
            ctx.db.ledger.transfer(
                &payer,
                &Holder::Pool(mk),
                lt_cost,
                &MoneyCause::Moved("set_rumor".to_owned()),
            )
        } else {
            ctx.db
                .ledger
                .burn(&payer, lt_cost, &MoneyCause::Custom("set_rumor".to_owned()))
        };
        if let Err(e) = paid {
            return err("ledger_error", e.to_string());
        }
    }
    let name_of = |s: &str, fallback: &str| {
        if s.is_empty() {
            fallback.to_owned()
        } else {
            s.to_owned()
        }
    };
    let region_name = lead
        .region_id
        .parse::<sim_core::RegionId>()
        .ok()
        .and_then(|r| ctx.db.regions.get(r))
        .map_or_else(|| lead.region_id.clone(), |r| r.name.clone());
    let venue_name = parse_place_id(&lead.venue_place_id)
        .and_then(|l| ctx.db.places.get(l))
        .map_or_else(|| lead.venue_place_id.clone(), |p| p.name.clone());
    let piece_name = ctx
        .game_data
        .and_then(|gd| gd.combat_items.get_by_key(&lead.piece))
        .map_or_else(|| lead.piece.clone(), |d| name_of(&d.name, &lead.piece));
    let line = match lead.kind {
        "auction" => format!(
            "Rumour links a missing piece of {set_name} ({piece_name}) to an auction at {venue_name} ({region_name})."
        ),
        "holder_region" => format!(
            "Word places a missing piece of {set_name} ({piece_name}) with a {} within {region_name}.",
            lead.holder_kind.replace('_', " ")
        ),
        "region_rumor" => format!(
            "Travellers speak of a missing piece of {set_name} ({piece_name}) resting somewhere in {region_name}."
        ),
        _ => format!(
            "No holder is known for {set_name} ({piece_name}); brokers at {venue_name} ({region_name}) trade leads."
        ),
    };
    let lead_id = format!("set_rumor|{set_id}|{}", lead.piece);
    let rec = json!({
        "id": lead_id,
        "kind": "set_rumor",
        "set_id": set_id,
        "set_name": set_name,
        "piece_id": lead.piece,
        "piece_name": piece_name,
        "lead_kind": lead.kind,
        "region": lead.region_id,
        "region_name": region_name,
        "venue_place_id": lead.venue_place_id,
        "venue_name": venue_name,
        "auction_id": lead.auction_id,
        "holder_kind": lead.holder_kind,
        "line": line,
    });
    let mut leads = ctx
        .session
        .knowledge
        .get("set_rumor_leads")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    leads.retain(|l| l.get("id").and_then(Value::as_str) != Some(lead_id.as_str()));
    leads.push(rec);
    ctx.session
        .knowledge
        .insert("set_rumor_leads".to_owned(), Value::Array(leads));
    ctx.session.knowledge.insert(
        "tracked_set_rumor".to_owned(),
        Value::String(set_id.to_owned()),
    );
    commit_season_budget(ctx, pid, next_season);
    ack("track_set_rumor", format!("{line} (paid {lt_cost:.0} LT)"))
}
