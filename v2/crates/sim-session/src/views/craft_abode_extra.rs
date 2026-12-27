//! Extracted barter, economy, and place view builders split from `craft_abode.rs`
//! to keep every file `<= 780` LOC.

use serde_json::Value;
use sim_api::{
    BarterDetailView, BarterItemDto, BarterPeerDto, DiscoveryClueDto, EconomyDetailView,
    EconomySpreadDto, PlaceDetailView, PlaceResidentSummaryDto, SectTreasuryRowDto,
};
use sim_core::{Breakdown, IdKey, PersonId, PlaceId, SectId};
use sim_state::{Holder, SessionState, WorldDb, parse_prefixed_id};

use super::super::{len_u32, parse_tile, resolve_person_id, sect_name};

/// Builds live [`BarterDetailView`] against the nearest colocated living peer NPC.
#[must_use]
pub fn build_barter_detail(session: &SessionState, db: &WorldDb) -> BarterDetailView {
    build_barter_detail_for(None, session, db)
}

/// Returns `true` when `npc_id` is non-hostile (`attitude >= -20`) and holds at least one
/// Tier-1 fungible barter item matching `op_barter_tier1` (`world_misc_auction.rs:71-97`, `P1-S5`).
fn peer_has_tier1_barter_stock(db: &WorldDb, npc_id: PersonId) -> bool {
    let Some(npc) = db.people.get(npc_id) else {
        return false;
    };
    if sim_world::economy::barter::barter_partner_attitude(npc) < -20 {
        return false;
    }
    let npc_protected = sim_world::economy::outbound::protected_item_ids(npc);
    let npc_str = npc_id.to_string();
    db.items_by_owner(&npc_str).iter().copied().any(|id| {
        db.items.get(id).is_some_and(|it| {
            let basic_ok = it.bound != Some(true)
                && it.reserved != Some(true)
                && it.consigned != Some(true)
                && it.lost != Some(true)
                && it.qty.unwrap_or(1.0) > 0.0
                && !sim_world::economy::outbound::is_planted_herb(it)
                && it
                    .plot
                    .as_ref()
                    .and_then(Value::as_f64)
                    .is_none_or(|pl| pl < 0.0)
                && it.extras.get("destroyed_year").is_none_or(Value::is_null)
                && !npc_protected.contains(&it.id);
            basic_ok
                && !sim_world::economy::is_non_fungible(it)
                && !sim_world::economy::market_eval::is_item_unique(it)
                && !it.named.as_deref().is_some_and(|s| !s.is_empty())
                && it.tier.unwrap_or(0) <= 1
        })
    })
}

/// Builds live [`BarterDetailView`] enforcing colocation, `npc_barter_items` gating/pricing
/// on partner items, and `is_non_fungible` + outbound protection + `v_appraised` on player items.
#[must_use]
pub fn build_barter_detail_for(
    requested_partner_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
) -> BarterDetailView {
    let pid = resolve_person_id(None, session, db);
    let player = pid.and_then(|id| db.people.get(id));
    let self_key = pid.map(|id| id.to_string()).unwrap_or_default();
    let player_loc = player.and_then(|p| p.location_id.clone());
    let mut candidate_pids: Vec<PersonId> = player_loc
        .as_deref()
        .and_then(|loc| parse_prefixed_id::<PlaceId>("l", loc))
        .map(|lid| {
            db.by_place(lid)
                .iter()
                .copied()
                .filter(|id| {
                    id.to_string() != self_key
                        && db.people.get(*id).is_some_and(|p| p.alive && !p.is_beast)
                })
                .collect()
        })
        .unwrap_or_default();
    if candidate_pids.is_empty() && player_loc.is_none() {
        candidate_pids = db
            .living()
            .iter()
            .copied()
            .filter(|id| {
                id.to_string() != self_key && db.people.get(*id).is_some_and(|p| !p.is_beast)
            })
            .collect();
    }
    let has_requested = requested_partner_id
        .map(str::trim)
        .is_some_and(|s| !s.is_empty());
    if !has_requested {
        // P1-S5: rank non-hostile Tier-1-capable peers ahead of Tier-2-only/empty peers
        // while preserving `PersonId` order within each tier.
        candidate_pids.sort_by_key(|&id| (!peer_has_tier1_barter_stock(db, id), id.get()));
    }
    let mut partner_ids: Vec<String> = candidate_pids
        .into_iter()
        .take(20)
        .map(|id| id.to_string())
        .collect();
    let partner_pid = requested_partner_id
        .map(str::trim)
        .filter(|s| !s.is_empty() && *s != self_key)
        .and_then(|s| s.parse::<PersonId>().ok())
        .filter(|id| {
            db.people.get(*id).is_some_and(|p| {
                p.alive && !p.is_beast && (player_loc.is_none() || p.location_id == player_loc)
            })
        })
        .or_else(|| partner_ids.first().and_then(|s| s.parse::<PersonId>().ok()));
    let partner_id = partner_pid.map(|id| id.to_string());
    // RC16-5C-10 (`R9_N20 P3-01`): keep active `partner_id` in `partner_ids` even past `.take(20)`.
    if let Some(ref active_pid) = partner_id
        && !partner_ids.iter().any(|x| x == active_pid)
    {
        partner_ids.push(active_pid.clone());
    }
    let partner = partner_pid.and_then(|id| db.people.get(id));

    let loc_str = player_loc.as_deref().unwrap_or("");
    let player_items = if let Some(p) = player {
        let protected = sim_world::economy::outbound::protected_item_ids(p);
        db.items_by_owner(&self_key)
            .iter()
            .filter_map(|iid| db.items.get(*iid))
            .filter(|it| {
                !sim_world::economy::outbound::is_destroyed(it)
                    && it.lost != Some(true)
                    && it.shelf_protected != Some(true)
                    && !sim_world::economy::outbound::is_planted_herb(it)
                    && !sim_world::economy::outbound::is_forbidden_manual_here(db, it, loc_str)
                    && !it.bound.unwrap_or(false)
                    && !it.reserved.unwrap_or(false)
                    && !it.consigned.unwrap_or(false)
                    && !protected.iter().any(|id| id == &it.id)
                    && p.natal_item_id.as_deref() != Some(it.id.as_str())
                    && sim_world::economy::is_non_fungible(it)
            })
            .take(40)
            .map(|it| BarterItemDto {
                item_id: it.id.clone(),
                name: it.name.clone().unwrap_or_else(|| it.id.clone()),
                value_lt: sim_world::economy::v_appraised(it) as f64,
                category: it.kind.clone().unwrap_or_else(|| "misc".to_owned()),
            })
            .collect()
    } else {
        Vec::new()
    };

    let partner_items = partner_pid
        .map(|npid| {
            sim_world::economy::npc_barter_items(db, npid)
                .into_iter()
                .filter(|entry| !entry.locked)
                .filter_map(|entry| {
                    let it = db.items.get(entry.item_id)?;
                    Some(BarterItemDto {
                        item_id: it.id.clone(),
                        name: it.name.clone().unwrap_or_else(|| it.id.clone()),
                        value_lt: entry.v_ask as f64,
                        category: it.kind.clone().unwrap_or_else(|| "misc".to_owned()),
                    })
                })
                .take(40)
                .collect()
        })
        .unwrap_or_default();

    let peers: Vec<BarterPeerDto> = partner_ids
        .iter()
        .filter_map(|id_str| {
            let ppid = id_str.parse::<PersonId>().ok()?;
            let p = db.people.get(ppid)?;
            Some(BarterPeerDto {
                person_id: p.id.clone(),
                name: p.name.clone(),
                age: p.age,
                realm_index: p.realm_index as i32,
            })
        })
        .collect();

    let partner_attitude = partner.map_or(0, |npc| {
        sim_world::economy::barter::barter_partner_attitude(npc).clamp(-100, 100) as i32
    });
    let partner_cash_max = partner.map_or(0.0, |npc| {
        sim_world::economy::market_eval::npc_cash_max(db, npc) as f64
    });

    BarterDetailView {
        partner_id,
        partner_name: partner.map_or_else(|| "No Peer Available".to_owned(), |p| p.name.clone()),
        partner_ids,
        partner_attitude,
        player_items,
        partner_items,
        player_balance: db.ledger.balance(&Holder::Player),
        peers,
        partner_age: partner.map(|p| p.age),
        partner_realm_index: partner.map(|p| p.realm_index as i32),
        partner_cash_max,
    }
}

/// Builds live [`EconomyDetailView`] with uncapped regional price spreads, active sect treasuries,
/// and Formula H conservation (`IC-05`, `RC5C-P1-01`).
#[must_use]
pub fn build_economy_detail(db: &WorldDb) -> EconomyDetailView {
    let people_order: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    let sect_order: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    let total_money_m = db.ledger.total_m(&people_order, &sect_order);
    let player_balance = db.ledger.balance(&Holder::Player);
    let ledger_gap = db.ledger.ledger_gap(&people_order, &sect_order);

    let spreads: Vec<EconomySpreadDto> = db
        .markets
        .iter()
        .filter(|(k, _)| k.starts_with("mk:s"))
        .map(|(mk, rec)| {
            let sid = mk.strip_prefix("mk:").unwrap_or(mk);
            let label = sect_name(db, Some(sid)).unwrap_or_else(|| mk.clone());
            let region_id = rec
                .fields
                .get("region_id")
                .and_then(Value::as_str)
                .or_else(|| {
                    rec.fields
                        .get("regions")
                        .and_then(Value::as_array)
                        .and_then(|a| a.first())
                        .and_then(Value::as_str)
                })
                .unwrap_or("")
                .to_owned();
            let price_index = rec
                .fields
                .get("price_index")
                .and_then(Value::as_f64)
                .or_else(|| {
                    let classes = rec.fields.get("classes")?.as_object()?;
                    let (sum, cnt) = classes.values().fold((0.0_f64, 0_usize), |(s, n), cv| {
                        cv.get("p")
                            .and_then(Value::as_f64)
                            .map_or((s, n), |p| (s + p, n + 1))
                    });
                    (cnt > 0).then(|| sum / (cnt as f64))
                })
                .unwrap_or(1.0);
            EconomySpreadDto {
                market_id: mk.clone(),
                region_id,
                label,
                price_index,
                pool_balance_lt: db
                    .ledger
                    .balance(&Holder::Pool(sim_state::MarketKey(sid.to_owned()))),
            }
        })
        .collect();

    let mut sect_treasuries: Vec<SectTreasuryRowDto> = db
        .sects
        .iter()
        .filter(|(_, s)| {
            let st = s
                .status
                .as_deref()
                .or(s.state.as_deref())
                .unwrap_or("active");
            st == "active"
        })
        .map(|(sid, s)| {
            let member_count = len_u32(
                db.by_sect(sid)
                    .iter()
                    .filter(|&&pid| db.people.get(pid).is_some_and(|p| p.alive))
                    .count(),
            );
            SectTreasuryRowDto {
                sect_id: s.id.clone(),
                name: s.name.clone(),
                treasury_lt: db.ledger.balance(&Holder::Sect(sid)),
                member_count,
            }
        })
        .collect();
    sect_treasuries.sort_by(|a, b| {
        b.treasury_lt
            .total_cmp(&a.treasury_lt)
            .then_with(|| a.sect_id.cmp(&b.sect_id))
    });

    let mut conservation = Breakdown::new("economy.ledger_conservation");
    conservation.base("economy.non_player_m", total_money_m);
    conservation.add("economy.player_purse", player_balance);
    conservation.add("economy.formula_h_gap", ledger_gap);

    let open_tournament_id = db.world.w_world_ledgers.as_ref().and_then(|l| {
        let meta = l.get("open_tournament_meta");
        let settled = meta.is_some_and(|m| {
            m.get("status").and_then(Value::as_str) == Some("settled")
                || m.get("player_challenged").and_then(Value::as_bool) == Some(true)
        });
        let is_open = !settled
            && (l
                .get("open_tournament")
                .or_else(|| l.get("open_tournament_open"))
                .and_then(Value::as_bool)
                .unwrap_or(false)
                || meta
                    .and_then(|m| m.get("status"))
                    .and_then(Value::as_str)
                    .is_some_and(|st| matches!(st, "open" | "announced" | "active")));
        if !is_open {
            return None;
        }
        l.get("open_tournament_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| {
                l.get("open_tournament_meta")
                    .and_then(|m| m.get("tournament_id").or_else(|| m.get("id")))
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
            })
            .or_else(|| {
                l.get("open_tournament_place_id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
            })
            .map(str::to_owned)
            .or_else(|| Some("open_tournament".to_owned()))
    });

    EconomyDetailView {
        total_money_m,
        player_balance,
        ledger_gap,
        market_count: len_u32(spreads.len()),
        sect_treasury_count: len_u32(sect_treasuries.len()),
        spreads,
        conservation,
        sect_treasuries,
        open_tournament_id,
    }
}

/// Builds live [`PlaceDetailView`] for `place_id` (`C-11`, `RC5C-P3-02`, `RC14-5C-01`).
#[must_use]
pub fn build_place_detail(place_id: &str, db: &WorldDb) -> Option<PlaceDetailView> {
    build_place_detail_for(place_id, None, true, db)
}

/// Builds live [`PlaceDetailView`] gating hidden & undiscovered places (`RC14-5C-01`).
#[must_use]
pub fn build_place_detail_for(
    place_id: &str,
    session: Option<&SessionState>,
    is_observer: bool,
    db: &WorldDb,
) -> Option<PlaceDetailView> {
    let lid = parse_prefixed_id::<PlaceId>("l", place_id.trim())?;
    let pl = db.places.get(lid)?;
    if !super::super::is_place_visible(pl, session, db, is_observer) {
        return None;
    }
    // Match `views/world.rs` precedence: `holder` -> `territory` -> `sect_id` -> `region.holder` (`RC5C-P3-02`).
    let owner_sect_id = pl
        .holder
        .as_ref()
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| {
            pl.territory
                .as_ref()
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
        })
        .or_else(|| pl.sect_id.clone().filter(|s| !s.is_empty()))
        .or_else(|| {
            pl.region_id
                .as_deref()
                .and_then(|rid| rid.parse().ok())
                .and_then(|rid| db.regions.get(rid))
                .and_then(|r| r.holder.as_ref())
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
        });
    let living_residents: Vec<PlaceResidentSummaryDto> = db
        .by_place(lid)
        .iter()
        .filter_map(|pid| {
            let p = db.people.get(*pid)?;
            (p.alive && !p.is_beast).then(|| PlaceResidentSummaryDto {
                person_id: p.id.clone(),
                name: p.name.clone(),
            })
        })
        .collect();
    let residents_sample = living_residents
        .iter()
        .take(8)
        .map(|r| r.name.clone())
        .collect();
    let great_project_id = db
        .great_projects
        .keys()
        .find(|k| k.as_str() == pl.id.as_str())
        .cloned();

    let clues: Vec<DiscoveryClueDto> = session
        .and_then(|s| s.knowledge.get("clues"))
        .and_then(Value::as_array)
        .map(|arr| {
            let found_map = session
                .and_then(|s| s.knowledge.get("found"))
                .and_then(Value::as_object);
            arr.iter()
                .enumerate()
                .filter_map(|(idx, clue)| {
                    let obj = clue.as_object()?;
                    if obj.get("debunked").and_then(Value::as_bool) == Some(true) {
                        return None;
                    }
                    let c_place = obj.get("place_id").and_then(Value::as_str).unwrap_or("");
                    let c_reg = obj.get("region_id").and_then(Value::as_str).unwrap_or("");
                    let matches_here = c_place == pl.id
                        || (c_place.is_empty()
                            && !c_reg.is_empty()
                            && pl.region_id.as_deref() == Some(c_reg));
                    if !matches_here {
                        return None;
                    }
                    let clue_id = obj
                        .get("id")
                        .or_else(|| obj.get("slot"))
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                        .unwrap_or_else(|| format!("clue_{idx}"));
                    let text = obj
                        .get("text")
                        .or_else(|| obj.get("hint"))
                        .or_else(|| obj.get("title"))
                        .and_then(Value::as_str)
                        .unwrap_or(&clue_id)
                        .to_owned();
                    let slot = obj.get("slot").and_then(Value::as_str).unwrap_or("");
                    let resolved = obj
                        .get("resolved")
                        .and_then(Value::as_bool)
                        .unwrap_or(false)
                        || (!slot.is_empty() && found_map.is_some_and(|f| f.contains_key(slot)));
                    Some(DiscoveryClueDto {
                        clue_id,
                        text,
                        resolved,
                    })
                })
                .collect()
        })
        .unwrap_or_default();

    Some(PlaceDetailView {
        place_id: pl.id.clone(),
        name: pl.name.clone(),
        place_kind: pl.kind.clone().unwrap_or_else(|| "site".to_owned()),
        province_id: pl.province_id.clone(),
        region_id: pl.region_id.clone(),
        owner_sect_name: sect_name(db, owner_sect_id.as_deref()),
        owner_sect_id,
        qi_density: pl
            .qi
            .as_ref()
            .and_then(|q| q.get("land_density"))
            .and_then(Value::as_f64)
            .or(pl.density)
            .unwrap_or(0.0),
        danger: pl.danger.unwrap_or(0.0),
        has_market: pl.market.unwrap_or(false),
        is_famous: pl.famous.unwrap_or(false),
        tile: parse_tile(pl.tile.as_ref()),
        resident_count: len_u32(living_residents.len()),
        residents_sample,
        great_project_id,
        hall_of: pl
            .hall_of
            .as_ref()
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned),
        residents: living_residents,
        clues,
    })
}
