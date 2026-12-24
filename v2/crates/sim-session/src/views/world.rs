//! Live `SectDetail`, `ProvinceDetail`, `Rankings`, and `MarketDetail` view builders.

use serde_json::Value;
use sim_api::{
    AuctionSummaryDto, GreatProjectSummaryDto, MarketPriceDto, MarketShowcaseLotDto, MarketView,
    ProvinceBuildingDto, ProvinceDetailView, ProvincePlaceDto, RankingRowDto, RankingsView,
    SectLeverDto, SectMemberRowDto, SectView, SectWarDto, SectWorkDto,
};
use sim_core::{Breakdown, IdKey, PersonId, PlaceId, ProvinceId, SectId};
use sim_state::{Holder, MarketKey, SessionState, WorldDb, parse_prefixed_id};

use super::{len_u32, parse_tile, resolve_person_id, sect_name};

/// Builds a live [`SectView`] backed by `WorldDb::sects`, `by_sect`, and `MoneyLedger`.
#[must_use]
pub fn build_sect_detail(
    requested_sect_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
) -> Option<SectView> {
    let player_pid = resolve_person_id(None, session, db);
    let player_sect = player_pid
        .and_then(|pid| db.people.get(pid))
        .and_then(|p| p.sect_id.clone());

    let sid = requested_sect_id
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .and_then(|s| s.parse::<SectId>().ok())
        .filter(|&id| db.sects.get(id).is_some())
        .or_else(|| {
            player_sect
                .as_deref()
                .and_then(|s| s.parse::<SectId>().ok())
                .filter(|&id| db.sects.get(id).is_some())
        })
        .or_else(|| db.sects.iter().next().map(|(id, _)| id))?;

    let sect = db.sects.get(sid)?;
    let leader_name = sect
        .leader_id
        .as_deref()
        .and_then(|s| s.parse::<PersonId>().ok())
        .and_then(|pid| db.people.get(pid))
        .map(|p| p.name.clone());

    let mut diplomacy = Vec::new();
    if let Some(rel_obj) = sect.relation.as_ref().and_then(Value::as_object) {
        let wars_obj = sect.wars.as_ref().and_then(Value::as_object);
        let truce_obj = sect.truce.as_ref().and_then(Value::as_object);
        for (other_sid, val) in rel_obj {
            let status = if wars_obj.is_some_and(|w| w.contains_key(other_sid)) {
                "war"
            } else if truce_obj.is_some_and(|t| t.contains_key(other_sid)) {
                "truce"
            } else {
                let score = val.as_f64().unwrap_or(0.0);
                if score >= 50.0 {
                    "ally"
                } else if score <= -30.0 {
                    "rival"
                } else {
                    "neutral"
                }
            };
            diplomacy.push(SectWarDto {
                sect_id: other_sid.clone(),
                sect_name: sect_name(db, Some(other_sid.as_str()))
                    .unwrap_or_else(|| other_sid.clone()),
                status: status.to_owned(),
                relation_score: val.as_f64().unwrap_or(0.0),
            });
        }
    }

    let members: Vec<SectMemberRowDto> = db
        .by_sect(sid)
        .iter()
        .filter_map(|&pid| db.people.get(pid))
        .map(|p| SectMemberRowDto {
            person_id: p.id.clone(),
            name: p.name.clone(),
            rank: p.sect_rank.clone().unwrap_or_else(|| "outer".to_owned()),
            realm_index: p.realm_index as i32,
            level: p.level as i32,
            age: p.age,
        })
        .collect();

    let mut works = Vec::new();
    if let Some(due_obj) = sect.works_due.as_ref().and_then(Value::as_object) {
        let sav_obj = sect.works_saving.as_ref().and_then(Value::as_object);
        for (k, v) in due_obj {
            works.push(SectWorkDto {
                id: k.clone(),
                label: k.replace('_', " "),
                saved_lt: sav_obj
                    .and_then(|s| s.get(k))
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0),
                due_lt: v.as_f64().unwrap_or(0.0),
            });
        }
    }

    let mut levers = Vec::new();
    if let Some(dials) = sect.dials.as_ref().and_then(Value::as_object) {
        for (k, v) in dials {
            if let Some(num) = v.as_f64() {
                levers.push(SectLeverDto {
                    id: k.clone(),
                    label: k.replace('_', " "),
                    value: num,
                    min: 0.0,
                    max: 2.0,
                });
            }
        }
    }

    Some(SectView {
        sect_id: sect.id.clone(),
        key: sect.key.clone(),
        name: sect.name.clone(),
        sect_kind: sect.kind.clone().unwrap_or_else(|| "minor".to_owned()),
        status: sect
            .status
            .clone()
            .or_else(|| sect.state.clone())
            .unwrap_or_else(|| "active".to_owned()),
        alignment: sect
            .alignment
            .clone()
            .unwrap_or_else(|| "neutral".to_owned()),
        leader_id: sect.leader_id.clone(),
        leader_name,
        hq_place_id: sect.hq_place_id.clone(),
        treasury_lt: db.ledger.sect_treasury(sid),
        gross_income_lt: sect.gross_income.unwrap_or(0.0),
        member_count: len_u32(members.len()),
        capacity: sect.capacity.unwrap_or(0.0),
        hegemony_rank: sect.hegemony_rank.unwrap_or(0) as i32,
        diplomacy,
        members,
        works,
        levers,
        player_is_member: player_sect.as_deref() == Some(sect.id.as_str()),
    })
}

/// Builds a live [`ProvinceDetailView`] backed by `WorldDb::provinces`, `places`, and `great_projects`.
#[must_use]
pub fn build_province_detail(province_id: &str, db: &WorldDb) -> Option<ProvinceDetailView> {
    let vid = parse_prefixed_id::<ProvinceId>("v", province_id.trim()).or_else(|| {
        province_id
            .trim()
            .parse::<u32>()
            .ok()
            .and_then(ProvinceId::from_raw)
    })?;
    let prov = db.provinces.get(vid)?;
    let seat_place = prov
        .seat_place
        .as_deref()
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
        .and_then(|id| db.places.get(id));
    let owner_sect_id = seat_place
        .and_then(|p| p.holder.as_ref().and_then(Value::as_str))
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| seat_place.and_then(|p| p.sect_id.clone()));
    let owner_sect_name = sect_name(db, owner_sect_id.as_deref());
    let seat_tile = seat_place.and_then(|p| parse_tile(p.tile.as_ref()));

    let places: Vec<ProvincePlaceDto> = prov
        .places
        .iter()
        .filter_map(|ps| parse_prefixed_id::<PlaceId>("l", ps))
        .filter_map(|lid| db.places.get(lid))
        .map(|p| ProvincePlaceDto {
            id: p.id.clone(),
            name: p.name.clone(),
            kind: p.kind.clone().unwrap_or_default(),
            tile: parse_tile(p.tile.as_ref()).unwrap_or([0, 0]),
            density: p.density.unwrap_or(0.0),
            danger: p.danger.unwrap_or(0.0),
            has_market: p.market.unwrap_or(false),
        })
        .collect();

    let mut buildings = Vec::new();
    if let Some(obj) = prov.buildings.as_ref().and_then(Value::as_object) {
        for (k, v) in obj {
            buildings.push(ProvinceBuildingDto {
                id: k.clone(),
                name: k.replace('_', " "),
                level: v.as_i64().unwrap_or(1) as i32,
            });
        }
    }

    let great_projects: Vec<GreatProjectSummaryDto> = db
        .great_projects
        .values()
        .filter(|gp| gp.province_id == prov.id)
        .map(|gp| GreatProjectSummaryDto {
            id: gp.id.clone(),
            kind: gp.kind.clone(),
            name: gp
                .custom_name_en
                .clone()
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| gp.kind.replace('_', " ")),
            stage: gp.stage as i32,
            standing_state: gp.standing_state.clone(),
            pool_lt: gp.pool_lt,
            target_cost_lt: gp.target_cost,
        })
        .collect();

    let mut bd_pop = Breakdown::new("province.population");
    bd_pop.base("population", prov.population.unwrap_or(0.0));
    bd_pop.add("capacity", prov.capacity.unwrap_or(0.0));
    let mut bd_tax = Breakdown::new("province.tax_base");
    bd_tax.base("production_total", prov.production_total.unwrap_or(0.0));
    bd_tax.add("infra", prov.infra.unwrap_or(0.0));

    Some(ProvinceDetailView {
        province_id: prov.id.clone(),
        name: prov.name.clone(),
        region_id: prov.region_id.clone(),
        owner_sect_id,
        owner_sect_name,
        seat_place_id: prov.seat_place.clone(),
        seat_tile,
        population: prov.population.unwrap_or(0.0),
        tax_base: prov.production_total.unwrap_or(0.0),
        infra: prov.infra.unwrap_or(0.0),
        places,
        buildings,
        great_projects,
        breakdowns: vec![bd_pop, bd_tax],
    })
}

/// Builds the live paginated `T-1` combat power [`RankingsView`].
#[must_use]
pub fn build_rankings(
    realm_filter: Option<i32>,
    offset: u32,
    limit: u32,
    db: &WorldDb,
) -> RankingsView {
    let ratings_season = db
        .ratings
        .get(&"~season".to_owned())
        .and_then(|r| r.n)
        .unwrap_or(0) as i32;

    let mut scored: Vec<(f64, PersonId, RankingRowDto)> = Vec::new();
    for (key, rec) in db.ratings.iter() {
        if key.starts_with('~') {
            continue;
        }
        let Ok(pid) = key.parse::<PersonId>() else {
            continue;
        };
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        let r_idx = p.realm_index as i32;
        if let Some(rf) = realm_filter
            && r_idx != rf
        {
            continue;
        }
        let rating = rec.base.unwrap_or(0.0) + rec.offset.unwrap_or(0.0);
        scored.push((
            rating,
            pid,
            RankingRowDto {
                rank: 0,
                person_id: p.id.clone(),
                name: p.name.clone(),
                sect_id: p.sect_id.clone(),
                sect_name: sect_name(db, p.sect_id.as_deref()),
                realm_index: r_idx,
                level: p.level as i32,
                rating,
                prev_rating: rec.prev,
                matches: rec.n.unwrap_or(0).max(0) as u32,
            },
        ));
    }
    scored.sort_by(|a, b| b.0.total_cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));

    let total = len_u32(scored.len());
    let applied_limit = limit.clamp(1, 500);
    let rows = scored
        .into_iter()
        .enumerate()
        .skip(offset as usize)
        .take(applied_limit as usize)
        .map(|(idx, (_, _, mut row))| {
            row.rank = len_u32(idx + 1);
            row
        })
        .collect();

    RankingsView {
        ratings_season,
        realm_filter,
        offset,
        limit: applied_limit,
        total,
        rows,
    }
}

/// Builds a live regional [`MarketView`] backed by `WorldDb::markets`, `auctions`, and `MoneyLedger`.
#[must_use]
pub fn build_market_detail(requested_market_id: Option<&str>, db: &WorldDb) -> MarketView {
    let market_id = requested_market_id
        .map(str::trim)
        .filter(|s| !s.is_empty() && db.markets.contains_key(&(*s).to_owned()))
        .map(str::to_owned)
        .or_else(|| db.markets.keys().find(|k| k.starts_with("mk:")).cloned())
        .unwrap_or_else(|| "mk:default".to_owned());

    let mk_rec = db.markets.get(&market_id);
    let mut prices = Vec::new();
    if let Some(rec) = mk_rec
        && let Some(price_map) = rec
            .fields
            .get(&"prices".to_owned())
            .or_else(|| rec.fields.get(&"price_index".to_owned()))
            .and_then(Value::as_object)
    {
        let stock_map = rec
            .fields
            .get(&"stock".to_owned())
            .and_then(Value::as_object);
        for (gid, v) in price_map {
            let p_lt = v.as_f64().unwrap_or(1.0);
            prices.push(MarketPriceDto {
                good_id: gid.clone(),
                name: gid.replace('_', " "),
                price_lt: p_lt,
                price_index: p_lt,
                stock: stock_map
                    .and_then(|s| s.get(gid))
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0),
            });
        }
    }

    let owner_key = format!("market:{market_id}");
    let showcase_lots: Vec<MarketShowcaseLotDto> = db
        .items_by_owner(&owner_key)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .take(32)
        .map(|it| MarketShowcaseLotDto {
            item_id: it.id.clone(),
            name: it.name.clone().unwrap_or_else(|| it.id.clone()),
            kind: it.kind.clone().unwrap_or_default(),
            grade: it.grade.unwrap_or(0) as i32,
            price_lt: it.value.unwrap_or(0.0),
        })
        .collect();

    let auctions: Vec<AuctionSummaryDto> = db
        .auctions
        .iter()
        .map(|(_, a)| AuctionSummaryDto {
            auction_id: a.id.clone(),
            place_id: a.place_id.clone(),
            place_name: a.place_name.clone(),
            status: a.status.clone(),
            fire_season: a.fire_season as i32,
            lot_count: len_u32(a.lots.len()),
            is_great_seat: a.is_great_seat,
        })
        .collect();

    let pool_key = MarketKey(market_id.trim_start_matches("mk:").to_owned());
    MarketView {
        name: mk_rec
            .and_then(|r| r.fields.get(&"name".to_owned()))
            .and_then(Value::as_str)
            .unwrap_or(&market_id)
            .to_owned(),
        pool_balance_lt: db.ledger.balance(&Holder::Pool(pool_key.clone())),
        stash_balance_lt: db.ledger.balance(&Holder::Stash(pool_key)),
        market_id,
        prices,
        showcase_lots,
        auctions,
        player_balance_lt: db.ledger.balance(&Holder::Player),
    }
}
