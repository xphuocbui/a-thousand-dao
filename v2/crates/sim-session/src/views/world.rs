//! Live `SectDetail`, `ProvinceDetail`, `Rankings`, and `MarketDetail` view builders.

use serde_json::Value;
use sim_api::{
    AuctionSummaryDto, GreatProjectSummaryDto, MarketPriceDto, MarketShowcaseLotDto, MarketView,
    ProvinceBuildingDto, ProvinceDetailView, ProvincePlaceDto, RankingRowDto, RankingsView,
    SectLeverDto, SectMemberRowDto, SectView, SectWarDto, SectWorkDto,
};
use sim_core::{Breakdown, IdKey, PersonId, PlaceId, ProvinceId, SectId};
use sim_data::GameData;
use sim_state::{Holder, MarketKey, SessionState, WorldDb, parse_prefixed_id};

use super::{len_u32, parse_tile, place_name, resolve_person_id, sect_name, sect_rank_label};

/// Builds a live [`SectView`] backed by `WorldDb::sects`, `by_sect`, and `MoneyLedger`.
#[must_use]
pub fn build_sect_detail(
    requested_sect_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
) -> Option<SectView> {
    build_sect_detail_with_data(requested_sect_id, session, db, None)
}

/// Builds a live [`SectView`] enriched with `gd.sects_members` and `gd.sects_teaching` metadata.
#[must_use]
pub fn build_sect_detail_with_data(
    requested_sect_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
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
            let score = val.as_f64().unwrap_or(0.0);
            let status = if wars_obj.is_some_and(|w| w.contains_key(other_sid)) {
                "war"
            } else if truce_obj.is_some_and(|t| t.contains_key(other_sid)) {
                "truce"
            } else if score >= 50.0 {
                "ally"
            } else if score <= -30.0 {
                "rival"
            } else {
                "neutral"
            };
            diplomacy.push(SectWarDto {
                sect_id: other_sid.clone(),
                sect_name: sect_name(db, Some(other_sid.as_str()))
                    .unwrap_or_else(|| other_sid.clone()),
                status: status.to_owned(),
                relation_score: score,
            });
        }
    }

    let members: Vec<SectMemberRowDto> = db
        .by_sect(sid)
        .iter()
        .filter_map(|&pid| db.people.get(pid))
        .map(|p| {
            let raw_rank = p.sect_rank.as_deref().unwrap_or("outer");
            let rank = gd
                .and_then(|d| d.sects_members.rank_names.get(&raw_rank.to_owned()))
                .filter(|s| !s.is_empty())
                .cloned()
                .unwrap_or_else(|| sect_rank_label(raw_rank));
            SectMemberRowDto {
                person_id: p.id.clone(),
                name: p.name.clone(),
                rank,
                realm_index: p.realm_index as i32,
                level: p.level as i32,
                age: p.age,
            }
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
        let dial_kv = |k: &String, v: f64| SectLeverDto {
            id: k.clone(),
            label: k.replace('_', " "),
            value: v,
            min: 0.0,
            max: 4.0,
        };
        for (k, v) in dials {
            if let Some(num) = v.as_f64() {
                levers.push(dial_kv(k, num));
            }
        }
    } else if let Some(d) = gd
        && let Some(arch) = d.sects_members.sect_archetypes.get(&sect.key)
        && let Some(preset) = d.sects_members.archetype_dials.get(arch)
    {
        levers.extend(preset.iter().map(|(k, &val)| SectLeverDto {
            id: k.clone(),
            label: k.replace('_', " "),
            value: f64::from(val),
            min: 0.0,
            max: 4.0,
        }));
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
        .or_else(|| {
            db.markets
                .keys()
                .find(|k| k.as_str() == "mk:s1")
                .cloned()
                .or_else(|| {
                    db.markets
                        .iter()
                        .find(|(k, r)| {
                            k.starts_with("mk:s")
                                && r.fields
                                    .get(&"classes".to_owned())
                                    .and_then(Value::as_object)
                                    .is_some_and(|c| !c.is_empty())
                        })
                        .map(|(k, _)| k.clone())
                })
                .or_else(|| db.markets.keys().find(|k| k.starts_with("mk:")).cloned())
        })
        .unwrap_or_else(|| "mk:default".to_owned());

    let mk_rec = db.markets.get(&market_id);
    let sid_str = mk_rec
        .and_then(|r| r.fields.get(&"sect_id".to_owned()))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| market_id.strip_prefix("mk:").map(str::to_owned));
    let hub_place_id = mk_rec
        .and_then(|r| r.fields.get(&"hub_place_id".to_owned()))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| {
            sid_str
                .as_deref()
                .and_then(|s| s.parse::<SectId>().ok())
                .and_then(|sid| db.sects.get(sid))
                .and_then(|s| s.hq_place_id.clone())
        });

    let display_name =
        resolve_market_display_name(mk_rec, sid_str.as_deref(), hub_place_id.as_deref(), db);
    let prices = collect_market_prices(mk_rec);
    let showcase_lots =
        collect_showcase_lots(&market_id, sid_str.as_deref(), hub_place_id.as_deref(), db);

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

    let pool_key = MarketKey(
        sid_str
            .as_deref()
            .unwrap_or_else(|| market_id.trim_start_matches("mk:"))
            .to_owned(),
    );
    MarketView {
        name: display_name,
        pool_balance_lt: db.ledger.balance(&Holder::Pool(pool_key.clone())),
        stash_balance_lt: db.ledger.balance(&Holder::Stash(pool_key)),
        market_id,
        prices,
        showcase_lots,
        auctions,
        player_balance_lt: db.ledger.balance(&Holder::Player),
    }
}

fn resolve_market_display_name(
    mk_rec: Option<&sim_data::MarketRecord>,
    sid_str: Option<&str>,
    hub_place_id: Option<&str>,
    db: &WorldDb,
) -> String {
    if let Some(explicit) = mk_rec
        .and_then(|r| r.fields.get(&"name".to_owned()))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty() && !s.starts_with("mk:"))
    {
        return explicit.to_owned();
    }
    let s_name = sect_name(db, sid_str);
    let p_name = place_name(db, hub_place_id);
    match (s_name, p_name) {
        (Some(sn), Some(pn)) if pn != sn => format!("{sn} · {pn}"),
        (Some(sn), _) => format!("{sn} · Chợ Tông Môn"),
        (None, Some(pn)) => format!("{pn} · Phường Thị"),
        (None, None) => {
            if let Some(rid) = mk_rec
                .and_then(|r| r.fields.get(&"regions".to_owned()))
                .and_then(Value::as_array)
                .and_then(|arr| arr.first())
                .and_then(Value::as_str)
                .and_then(|rs| rs.parse().ok())
                .and_then(|rid| db.regions.get(rid))
            {
                return format!("{} · Phường Thị", rid.name);
            }
            "Phường Thị Trung Tâm".to_owned()
        }
    }
}

fn collect_market_prices(mk_rec: Option<&sim_data::MarketRecord>) -> Vec<MarketPriceDto> {
    let mut prices = Vec::new();
    let Some(rec) = mk_rec else {
        return prices;
    };
    if let Some(price_map) = rec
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
                name: market_good_label(gid),
                price_lt: p_lt,
                price_index: p_lt,
                stock: stock_map
                    .and_then(|s| s.get(gid))
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0),
            });
        }
        return prices;
    }

    let Some(classes) = rec
        .fields
        .get(&"classes".to_owned())
        .and_then(Value::as_object)
    else {
        return prices;
    };
    for (cid, cv) in classes {
        let Some(obj) = cv.as_object() else {
            continue;
        };
        let p_idx = obj.get("p").and_then(Value::as_f64).unwrap_or(1.0);
        let class_stock = obj
            .get("stock")
            .or_else(|| obj.get("s"))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        if let Some(pool) = obj.get("pool").and_then(Value::as_object)
            && !pool.is_empty()
        {
            for (gid, qty_val) in pool {
                let qty = qty_val.as_f64().unwrap_or(0.0);
                if qty <= 0.0 {
                    continue;
                }
                let base_lt = market_good_base_value(gid, cid);
                prices.push(MarketPriceDto {
                    good_id: gid.clone(),
                    name: market_good_label(gid),
                    price_lt: ((base_lt * p_idx) * 100.0).round() / 100.0,
                    price_index: p_idx,
                    stock: qty,
                });
            }
        } else {
            let base_lt = market_class_base_value(cid);
            prices.push(MarketPriceDto {
                good_id: cid.clone(),
                name: market_class_label(cid),
                price_lt: ((base_lt * p_idx) * 100.0).round() / 100.0,
                price_index: p_idx,
                stock: class_stock,
            });
        }
    }
    prices.sort_by(|a, b| a.good_id.cmp(&b.good_id));
    prices
}

fn collect_showcase_lots(
    market_id: &str,
    sid_str: Option<&str>,
    hub_place_id: Option<&str>,
    db: &WorldDb,
) -> Vec<MarketShowcaseLotDto> {
    let mut owner_keys = Vec::with_capacity(3);
    if let Some(hub) = hub_place_id {
        owner_keys.push(format!("market:{hub}"));
    }
    owner_keys.push(format!("market:{market_id}"));
    if let Some(sid) = sid_str {
        owner_keys.push(format!("market:{sid}"));
    }

    let mut seen = Vec::<String>::new();
    let mut lots = Vec::new();
    for owner_key in owner_keys {
        for &iid in db.items_by_owner(&owner_key) {
            let Some(it) = db.items.get(iid) else {
                continue;
            };
            if seen.iter().any(|k| k == &it.id) {
                continue;
            }
            seen.push(it.id.clone());
            let kind = it
                .kind
                .clone()
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| {
                    if it.extras.contains_key(&"par_key".to_owned()) {
                        "cong_phap".to_owned()
                    } else {
                        "treasure".to_owned()
                    }
                });
            let name = it
                .name
                .clone()
                .filter(|s| !s.is_empty())
                .or_else(|| {
                    it.tier_name
                        .as_deref()
                        .filter(|s| !s.is_empty())
                        .map(|tn| format!("{tn} · {}", kind_label_vi(&kind)))
                })
                .or_else(|| it.template_id.clone().filter(|s| !s.is_empty()))
                .unwrap_or_else(|| kind_label_vi(&kind).to_owned());
            let grade = it.grade.or(it.tier).unwrap_or(1).max(0) as i32;
            lots.push(MarketShowcaseLotDto {
                item_id: it.id.clone(),
                name,
                kind,
                grade,
                price_lt: it.value.unwrap_or(0.0),
            });
            if lots.len() >= 32 {
                return lots;
            }
        }
    }
    lots
}

fn kind_label_vi(kind: &str) -> &'static str {
    match kind {
        "cong_phap" => "Công Pháp",
        "herb" => "Linh Thảo",
        "material" => "Nguyên Liệu",
        "pill" => "Đan Dược",
        "talisman" => "Phù Lục",
        "artifact" => "Pháp Bảo",
        "storage" => "Trữ Vật",
        _ => "Kỳ Vật",
    }
}

fn market_class_label(cid: &str) -> String {
    let tier = cid.trim_start_matches(|c: char| !c.is_ascii_digit());
    let base = match cid.trim_end_matches(|c: char| c.is_ascii_digit()) {
        "herb" => "Linh Thảo",
        "ore" => "Linh Khoáng",
        "beast" => "Yêu Tài",
        "special" => "Kỳ Vật",
        "pill" => "Đan Dược",
        "talisman" => "Phù Lục",
        "artifact" => "Pháp Bảo",
        _ => return cid.replace('_', " "),
    };
    if tier.is_empty() {
        base.to_owned()
    } else {
        format!("{base} (Bậc {tier})")
    }
}

fn market_class_base_value(cid: &str) -> f64 {
    let tier: f64 = cid
        .trim_start_matches(|c: char| !c.is_ascii_digit())
        .parse::<f64>()
        .unwrap_or(1.0)
        .max(1.0);
    let base = match cid.trim_end_matches(|c: char| c.is_ascii_digit()) {
        "herb" => 10.0,
        "ore" => 25.0,
        "beast" => 20.0,
        "special" => 60.0,
        "pill" => 40.0,
        "talisman" => 30.0,
        "artifact" => 120.0,
        _ => 15.0,
    };
    base * tier * tier
}

fn market_good_base_value(gid: &str, cid: &str) -> f64 {
    match gid {
        "ngung_khi_thao" => 2.0,
        "thiet_tuyen_thao" => 3.0,
        "thanh_tam_lien" => 6.0,
        "hoa_linh_chi" => 10.0,
        "bach_kim_hoa" => 14.0,
        "thanh_lo_truc" => 18.0,
        "hoang_tinh_sam" => 20.0,
        "xich_huyet_dang" => 45.0,
        "thanh_phong_diep" => 48.0,
        "tu_loi_truc" => 55.0,
        "dia_nhu_sam" => 58.0,
        "bang_tam_thao" => 60.0,
        "u_minh_chi" => 68.0,
        "kim_tuy_qua" => 150.0,
        "thuy_nguyet_lan" => 155.0,
        "huyet_ngoc_qua" => 160.0,
        "han_suong_lien" => 165.0,
        "ngoc_tuy_chi" => 170.0,
        "hau_tho_linh_sam" => 185.0,
        "van_nien_moc_linh" => 400.0,
        "xich_tinh_linh_chi" => 620.0,
        "thai_duong_qua" => 680.0,
        "hu_khong_hoa" => 720.0,
        "huyen_hoang_qua" => 760.0,
        "anh_tam_lien" => 900.0,
        "thien_ha_ngoc_lien" => 2_600.0,
        "hon_nguyen_dao_chi" => 2_800.0,
        "hoa_than_qua" => 3_000.0,
        "linh_thach_khoang" | "linh_tuyen_thuy" => 8.0,
        "yeu_cot" => 10.0,
        "yeu_thu_bi" => 12.0,
        "tinh_thiet" => 15.0,
        "xich_dong" => 30.0,
        "han_ngoc" | "huyen_thiet" => 35.0,
        "yeu_dan" => 40.0,
        "linh_moc_tam" => 50.0,
        "huyen_hoang_thach" => 60.0,
        "han_thiet" | "huyen_bang_thach" => 65.0,
        "yeu_vuong_cot" => 70.0,
        "dia_hoa_tinh" => 80.0,
        "loi_kich_moc" => 120.0,
        "thien_thuy_ngoc" | "cuu_u_hoang_thach" | "hoa_hinh_yeu_dan" | "yeu_dan_kim" => 160.0,
        "tu_kim_sa" | "yeu_hon_tinh" => 180.0,
        "hau_tho_tinh" => 190.0,
        "huyen_bang_tinh" => 200.0,
        "thien_hoa_tinh" => 220.0,
        _ => market_class_base_value(cid),
    }
}

fn market_good_label(gid: &str) -> String {
    match gid {
        "ngung_khi_thao" => "Ngưng Khí Thảo",
        "thiet_tuyen_thao" => "Thiết Tuyến Thảo",
        "thanh_tam_lien" => "Thanh Tâm Liên",
        "hoa_linh_chi" => "Hỏa Linh Chi",
        "hoang_tinh_sam" => "Hoàng Tinh Sâm",
        "xich_huyet_dang" => "Xích Huyết Đằng",
        "bang_tam_thao" => "Băng Tâm Thảo",
        "kim_tuy_qua" => "Kim Tủy Quả",
        "van_nien_moc_linh" => "Vạn Niên Mộc Linh",
        "anh_tam_lien" => "Anh Tâm Liên",
        "hoa_than_qua" => "Hóa Thần Quả",
        "bach_kim_hoa" => "Bạch Kim Hoa",
        "thanh_lo_truc" => "Thanh Lộ Trúc",
        "tu_loi_truc" => "Tử Lôi Trúc",
        "thanh_phong_diep" => "Thanh Phong Diệp",
        "u_minh_chi" => "U Minh Chi",
        "dia_nhu_sam" => "Địa Nhũ Sâm",
        "han_suong_lien" => "Hàn Sương Liên",
        "huyet_ngoc_qua" => "Huyết Ngọc Quả",
        "ngoc_tuy_chi" => "Ngọc Tủy Chi",
        "hau_tho_linh_sam" => "Hậu Thổ Linh Sâm",
        "thuy_nguyet_lan" => "Thủy Nguyệt Lan",
        "thai_duong_qua" => "Thái Dương Quả",
        "hu_khong_hoa" => "Hư Không Hoa",
        "huyen_hoang_qua" => "Huyền Hoàng Quả",
        "xich_tinh_linh_chi" => "Xích Tinh Linh Chi",
        "hon_nguyen_dao_chi" => "Hỗn Nguyên Đạo Chi",
        "thien_ha_ngoc_lien" => "Thiên Hà Ngọc Liên",
        "linh_thach_khoang" => "Linh Thạch Khoáng",
        "tinh_thiet" => "Tinh Thiết",
        "yeu_dan" => "Yêu Đan",
        "han_ngoc" => "Hàn Ngọc",
        "xich_dong" => "Xích Đồng",
        "linh_moc_tam" => "Linh Mộc Tâm",
        "huyen_hoang_thach" => "Huyền Hoàng Thạch",
        "loi_kich_moc" => "Lôi Kích Mộc",
        "tu_kim_sa" => "Tử Kim Sa",
        "yeu_cot" => "Yêu Cốt",
        "yeu_thu_bi" => "Yêu Thú Bì",
        "linh_tuyen_thuy" => "Linh Tuyền Thủy",
        "dia_hoa_tinh" => "Địa Hỏa Tinh",
        "huyen_thiet" => "Huyền Thiết",
        "han_thiet" => "Hàn Thiết",
        "huyen_bang_thach" => "Huyền Băng Thạch",
        "yeu_vuong_cot" => "Yêu Vương Cốt",
        "thien_hoa_tinh" => "Thiên Hỏa Tinh",
        "thien_thuy_ngoc" => "Thiên Thủy Ngọc",
        "cuu_u_hoang_thach" => "Cửu U Hoàng Thạch",
        "hoa_hinh_yeu_dan" => "Hóa Hình Yêu Đan",
        "yeu_dan_kim" => "Kim Yêu Đan",
        "yeu_hon_tinh" => "Yêu Hồn Tinh",
        "huyen_bang_tinh" => "Huyền Băng Tinh",
        "hau_tho_tinh" => "Hậu Thổ Tinh",
        _ => return market_class_label(gid),
    }
    .to_owned()
}
