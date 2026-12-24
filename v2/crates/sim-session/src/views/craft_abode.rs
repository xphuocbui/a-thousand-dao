//! Live read-only view builders for Abode, Auction, Refining, Talismans, Beasts, Barter, Economy, and Place.

use serde_json::Value;
use sim_api::{
    AbodeDetailView, AbodePlotDto, AbodeWorkDto, AuctionDetailView, AuctionLotDto,
    AuctionSessionDto, BarterDetailView, BarterItemDto, BeastDto, BeastsDetailView,
    EconomyDetailView, EconomySpreadDto, InsectColonyDto, PlaceDetailView, RefiningDetailView,
    RefiningItemDto, RefiningRecipeDto, TalismanDetailView, TalismanItemDto, TalismanPatternDto,
};
use sim_core::{Breakdown, PersonId, PlaceId, SectId};
use sim_data::{DataVal, GameData};
use sim_rules::character::linh_can::LinhCan;
use sim_rules::character::stat_sheet::{SheetContext, build_with_context};
use sim_rules::crafting::alchemy::{all_recipes_from_gd, recipe_fuel_gd, recipe_odds_gd};
use sim_rules::crafting::refinery::{RefineRequest, compute_fuel, success_chance as refine_chance};
use sim_state::{Holder, SessionState, WorldDb, parse_prefixed_id};

use super::{json_f64, json_str, len_u32, parse_tile, place_name, resolve_person_id, sect_name};

/// Builds live [`AbodeDetailView`] from player abode state and hosting place.
#[must_use]
pub fn build_abode_detail(session: &SessionState, db: &WorldDb) -> AbodeDetailView {
    build_abode_detail_with_data(session, db, None)
}

/// Builds live [`AbodeDetailView`] populated with real `gd.map_works`, `gd.cave_abode`,
/// and all 28 `gd.items_herbs` definitions.
#[must_use]
pub fn build_abode_detail_with_data(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> AbodeDetailView {
    let pid = resolve_person_id(None, session, db);
    let person = pid.and_then(|id| db.people.get(id));
    let grade = person.and_then(|p| p.abode_grade).unwrap_or(0);
    let slot_label = person.and_then(|p| match p.abode_slot.as_ref()? {
        Value::String(s) => Some(s.clone()),
        Value::Object(m) => m.get("id").and_then(Value::as_str).map(str::to_owned),
        _ => None,
    });
    let place_id = person.and_then(|p| p.home_id.clone().or_else(|| p.location_id.clone()));
    let place = place_id
        .as_deref()
        .and_then(|raw| parse_prefixed_id::<PlaceId>("l", raw))
        .and_then(|lid| db.places.get(lid));
    let qi_density = place
        .and_then(|pl| {
            pl.qi
                .as_ref()
                .and_then(|q| q.get("land_density"))
                .and_then(Value::as_f64)
                .or(pl.density)
        })
        .unwrap_or(1.0);

    let plot_count = gd
        .and_then(|d| d.cave_abode.config.get("grades"))
        .and_then(DataVal::as_list)
        .and_then(|list| list.get(grade.max(0) as usize))
        .and_then(|g| g.get("field_plots"))
        .and_then(DataVal::as_i64)
        .map_or_else(|| grade.max(0) as usize, |n| n.max(0) as usize);
    let saved_plots = person
        .and_then(|p| p.extras.get("herb_plots"))
        .and_then(Value::as_array);
    let total_plots = plot_count.max(saved_plots.map_or(0, Vec::len));
    let plots = (0..total_plots)
        .map(|i| {
            if let Some(entry) = saved_plots.and_then(|arr| arr.get(i)) {
                let herb_id = json_str(Some(entry), "herb_id");
                let age = json_f64(Some(entry), "age", 0.0);
                let mature = json_f64(Some(entry), "mature_age", 4.0).max(0.01);
                let progress = (age / mature).clamp(0.0, 1.0);
                let seasons_left = ((mature - age).max(0.0) * 4.0).ceil() as u32;
                AbodePlotDto {
                    plot_index: i as u32,
                    herb_name: herb_id.clone().unwrap_or_else(|| "Planted Herb".to_owned()),
                    herb_id,
                    progress,
                    seasons_left,
                    ripe: age >= mature,
                }
            } else {
                AbodePlotDto {
                    plot_index: i as u32,
                    herb_id: None,
                    herb_name: "Empty Plot".to_owned(),
                    progress: 0.0,
                    seasons_left: 0,
                    ripe: false,
                }
            }
        })
        .collect();

    let built_works = person
        .and_then(|p| p.extras.get("abode_works"))
        .and_then(Value::as_array);
    let has_work =
        |id: &str| built_works.is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(id)));
    let works: Vec<AbodeWorkDto> = if let Some(data) = gd
        && !data.map_works.works.is_empty()
    {
        data.map_works
            .works
            .iter()
            .map(|(wid, wval)| {
                let name = wval
                    .get("name")
                    .and_then(DataVal::as_str)
                    .filter(|s| !s.is_empty())
                    .unwrap_or(wid)
                    .to_owned();
                let category = wval
                    .get("category")
                    .or_else(|| wval.get("kind"))
                    .and_then(DataVal::as_str)
                    .unwrap_or("work")
                    .to_owned();
                let cost_lt = wval
                    .get("cost_lt")
                    .or_else(|| wval.get("cost"))
                    .and_then(DataVal::as_f64)
                    .unwrap_or(200.0 * (grade.max(1) as f64));
                AbodeWorkDto {
                    work_id: wid.clone(),
                    name,
                    category,
                    built: has_work(wid),
                    cost_lt,
                    saved_lt: 0.0,
                }
            })
            .collect()
    } else {
        vec![
            AbodeWorkDto {
                work_id: "tu_linh_array".to_owned(),
                name: "Tu Linh Array".to_owned(),
                category: "formation".to_owned(),
                built: grade > 0 || has_work("sect_array"),
                cost_lt: 200.0 * (grade.max(1) as f64),
                saved_lt: 0.0,
            },
            AbodeWorkDto {
                work_id: "pill_chamber".to_owned(),
                name: "Alchemy Chamber".to_owned(),
                category: "building".to_owned(),
                built: grade >= 2 || has_work("earth_fire_furnace"),
                cost_lt: 450.0,
                saved_lt: 0.0,
            },
        ]
    };

    let known_herbs: Vec<String> = if let Some(data) = gd
        && !data.items_herbs.herbs.is_empty()
    {
        data.items_herbs
            .herbs
            .iter()
            .map(|(_, key, _)| key.to_owned())
            .collect()
    } else {
        Vec::new()
    };

    AbodeDetailView {
        has_abode: grade > 0 || slot_label.is_some(),
        abode_grade: grade as i32,
        abode_slot: slot_label,
        place_id: place_id.clone(),
        place_name: place.map_or_else(|| "Unclaimed Cavern".to_owned(), |p| p.name.clone()),
        qi_density,
        array_level: grade.max(0) as i32,
        unpaid_seasons: person.and_then(|p| p.abode_unpaid).unwrap_or(0) as i32,
        player_balance: db.ledger.balance(&Holder::Player),
        plots,
        works,
        known_herbs,
    }
}

/// Builds live [`AuctionDetailView`] across all auctions in `WorldDb::auctions`.
#[must_use]
pub fn build_auction_detail(session: &SessionState, db: &WorldDb) -> AuctionDetailView {
    let mut auctions = Vec::new();
    let mut active_auction_id = None;
    let mut lots = Vec::new();
    let player_id = session.player_id.as_str();

    for (_, auc) in db.auctions.iter() {
        if active_auction_id.is_none() {
            active_auction_id = Some(auc.id.clone());
            for (idx, lv) in auc.lots.iter().enumerate() {
                let consignor = json_str(Some(lv), "consignor_id");
                lots.push(AuctionLotDto {
                    lot_id: json_str(Some(lv), "id").unwrap_or_else(|| format!("lot_{idx}")),
                    item_id: json_str(Some(lv), "item_id"),
                    name: json_str(Some(lv), "name").unwrap_or_else(|| format!("Lot #{}", idx + 1)),
                    category: json_str(Some(lv), "category")
                        .unwrap_or_else(|| "artifact".to_owned()),
                    reserve_lt: json_f64(
                        Some(lv),
                        "reserve_lt",
                        json_f64(Some(lv), "reserve", 0.0),
                    ),
                    current_bid_lt: json_f64(Some(lv), "current_bid", 0.0),
                    leader_id: json_str(Some(lv), "leader_id"),
                    watched: lv.get("watched").and_then(Value::as_bool).unwrap_or(false),
                    is_player_consigned: consignor.as_deref() == Some(player_id)
                        && !player_id.is_empty(),
                    status: json_str(Some(lv), "status").unwrap_or_else(|| "open".to_owned()),
                });
            }
        }
        auctions.push(AuctionSessionDto {
            auction_id: auc.id.clone(),
            place_id: auc.place_id.clone(),
            place_name: if auc.place_name.is_empty() {
                place_name(db, Some(&auc.place_id)).unwrap_or_else(|| auc.place_id.clone())
            } else {
                auc.place_name.clone()
            },
            status: auc.status.clone(),
            year: auc.year as i32,
            season: auc.season.max(0) as u32,
            is_great_seat: auc.is_great_seat,
            open_lots: len_u32(auc.lots.len()),
        });
    }

    let claim_box_count = if player_id.is_empty() {
        0
    } else {
        let prefix = format!("claim:{player_id}");
        len_u32(
            db.items
                .iter()
                .filter(|(_, it)| it.owner_id.as_deref() == Some(prefix.as_str()))
                .count(),
        )
    };
    AuctionDetailView {
        active_auction_id,
        auctions,
        lots,
        claim_box_count,
        reserved_fee_lt: db.ledger.total_held_fees(),
        player_balance: db.ledger.balance(&Holder::Player),
    }
}

/// Builds live [`RefiningDetailView`] from player inventory and `GameData`.
#[must_use]
pub fn build_refining_detail(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> RefiningDetailView {
    let pid = resolve_person_id(None, session, db);
    let person = pid.and_then(|id| db.people.get(id));
    let owner_key = pid.map(|id| id.to_string()).unwrap_or_default();

    let items: Vec<RefiningItemDto> = if owner_key.is_empty() {
        Vec::new()
    } else {
        db.items_by_owner(&owner_key)
            .iter()
            .filter_map(|iid| db.items.get(*iid))
            .map(|it| RefiningItemDto {
                item_id: it.id.clone(),
                name: it.name.clone().unwrap_or_else(|| it.id.clone()),
                tier: it.tier.unwrap_or(1) as i32,
                grade: it.grade.unwrap_or(0) as i32,
                is_natal: person.and_then(|p| p.natal_item_id.as_deref()) == Some(it.id.as_str()),
            })
            .take(80)
            .collect()
    };

    let mut recipes = Vec::new();
    if let Some(data) = gd {
        let dan_lv = person
            .and_then(|p| p.skills.as_ref())
            .and_then(|s| s.get("dan_dao"))
            .map_or(0, |e| e.level);
        let khi_lv = person
            .and_then(|p| p.skills.as_ref())
            .and_then(|s| s.get("luyen_khi"))
            .map_or(0, |e| e.level);
        let (hoa_p, kim_p, ngo_tinh, alch_stat, ref_stat) = if let Some(p) = person {
            let lc = LinhCan::from_person(p);
            let sh = build_with_context(data, p, &SheetContext::default(), &[]);
            (
                lc.purity("hoa"),
                lc.purity("kim"),
                p.thien_phu.as_ref().map_or(50.0, |t| t.ngo_tinh),
                sh.total("alchemy_success"),
                sh.total("refining_success"),
            )
        } else {
            (0.0, 0.0, 50.0, 0.0, 0.0)
        };
        let known_rec = person
            .and_then(|p| p.extras.get("known_recipes"))
            .and_then(Value::as_array);
        for rec in all_recipes_from_gd(data) {
            let odds = recipe_odds_gd(data, &rec.id, dan_lv, hoa_p, ngo_tinh, alch_stat, 0.0)
                .map_or(0.5, |b| (b.total / 100.0).clamp(0.0, 1.0));
            let fuel = recipe_fuel_gd(data, &rec.id, 1.0).unwrap_or(0) as f64;
            let known = dan_lv + 1 >= rec.min_level
                || known_rec.is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(&rec.id)));
            recipes.push(RefiningRecipeDto {
                recipe_id: rec.id,
                name: rec.name,
                category: "alchemy".to_owned(),
                tier: rec.tier.max(1),
                kiln_fee_lt: fuel,
                success_rate: odds,
                known,
            });
        }
        let mut tier_scales = [1.0_f64, 8.0, 60.0, 400.0, 3000.0];
        for (i, t) in data.items_artifacts.tiers.iter().take(5).enumerate() {
            if let Some(vs) = t.get("value_scale").and_then(DataVal::as_f64) {
                tier_scales[i] = vs;
            }
        }
        let mut grade_mults = [1.0_f64, 1.3, 1.7, 2.2];
        for (i, g) in data.items_artifacts.grades.iter().take(4).enumerate() {
            if let Some(pm) = g.get("power_mult").and_then(DataVal::as_f64) {
                grade_mults[i] = pm;
            }
        }
        for (_, key, diag) in data.crafting_diagrams.diagrams.iter() {
            let base_val = diag
                .fields
                .get("base_value")
                .and_then(DataVal::as_f64)
                .unwrap_or(100.0);
            let req = RefineRequest {
                base_value: base_val,
                tier: diag.grade.saturating_sub(1).min(4) as usize,
                skill_level: khi_lv,
                hoa_purity: hoa_p,
                kim_purity: kim_p,
                ngo_tinh,
                refining_success: ref_stat,
                tier_value_scales: tier_scales,
                grade_power_mults: grade_mults,
                ..RefineRequest::default()
            };
            let odds = (refine_chance(data, &req).total / 100.0).clamp(0.0, 1.0);
            let fuel = compute_fuel(data, &req, 1.0) as f64;
            let known = person.is_some_and(|p| {
                p.known_diagrams
                    .iter()
                    .chain(p.known_blueprints.iter())
                    .any(|v| v.as_str() == Some(key))
            });
            recipes.push(RefiningRecipeDto {
                recipe_id: key.to_owned(),
                name: diag.name.clone(),
                category: "forge".to_owned(),
                tier: diag.grade.max(1),
                kiln_fee_lt: fuel,
                success_rate: odds,
                known,
            });
        }
    }

    let multi_job = person.and_then(|p| p.extras.get("multi_job"));
    RefiningDetailView {
        player_id: pid.map(|id| id.to_string()),
        player_balance: db.ledger.balance(&Holder::Player),
        active_multi_job: multi_job.and_then(|v| json_str(Some(v), "kind")),
        multi_step_index: multi_job
            .and_then(|v| v.get("step"))
            .and_then(Value::as_u64)
            .unwrap_or(0) as u32,
        known_blueprint_count: person.map_or(0, |p| len_u32(p.known_blueprints.len())),
        recipes,
        items,
    }
}

/// Builds live [`TalismanDetailView`] from player talisman items and `GameData`.
#[must_use]
pub fn build_talisman_detail(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> TalismanDetailView {
    let pid = resolve_person_id(None, session, db);
    let person = pid.and_then(|id| db.people.get(id));
    let owner_key = pid.map(|id| id.to_string()).unwrap_or_default();

    let patterns = gd
        .map(|data| {
            data.crafting_talismans
                .talismans
                .iter()
                .map(|(_, key, t)| {
                    let req_pat = t
                        .fields
                        .get("requires_pattern")
                        .and_then(DataVal::as_bool)
                        .unwrap_or(false);
                    let known = !req_pat
                        || person.is_some_and(|p| {
                            p.known_talisman_patterns
                                .iter()
                                .any(|v| v.as_str() == Some(key))
                        });
                    let is_pb = t.fields.get("category").and_then(DataVal::as_str)
                        == Some("phu_bao")
                        || t.fields.get("use").and_then(DataVal::as_str) == Some("phu_bao")
                        || key.contains("phu_bao");
                    TalismanPatternDto {
                        pattern_id: key.to_owned(),
                        name: t.name.clone(),
                        element: t.element.clone(),
                        tier: t
                            .fields
                            .get("tier")
                            .and_then(DataVal::as_f64)
                            .map_or(1, |n| n.max(1.0) as u32),
                        known,
                        is_phu_bao: is_pb,
                    }
                })
                .collect()
        })
        .unwrap_or_default();

    let talismans = if owner_key.is_empty() {
        Vec::new()
    } else {
        db.items_by_owner(&owner_key)
            .iter()
            .filter_map(|iid| db.items.get(*iid))
            .filter(|it| {
                it.kind
                    .as_deref()
                    .is_some_and(|k| k.contains("talisman") || k.contains("phu"))
                    || it.is_phu_bao == Some(true)
            })
            .map(|it| TalismanItemDto {
                item_id: it.id.clone(),
                name: it.name.clone().unwrap_or_else(|| it.id.clone()),
                charges: it.charges.unwrap_or(1.0),
                max_charges: it.max_charges.unwrap_or(1.0),
                is_phu_bao: it.is_phu_bao == Some(true),
                active: !it.reserved.unwrap_or(false),
                guard_rule: it
                    .default_guard
                    .as_ref()
                    .and_then(Value::as_str)
                    .map(str::to_owned),
            })
            .collect()
    };

    TalismanDetailView {
        player_id: pid.map(|id| id.to_string()),
        sealing_exhaustion_seasons: person.map_or(0, |p| p.sealing_exhaustion_seasons as i32),
        active_sealing_job: person
            .and_then(|p| p.sealing_job.as_ref())
            .and_then(|v| json_str(Some(v), "pattern_id")),
        phu_bao_blind_auto_arm: person
            .and_then(|p| p.extras.get("phu_bao_blind_auto_arm"))
            .and_then(Value::as_bool)
            .unwrap_or(false),
        phu_bao_safety_latch: person
            .and_then(|p| p.extras.get("phu_bao_safety_latch"))
            .and_then(Value::as_bool)
            .unwrap_or(true),
        patterns,
        talismans,
    }
}

/// Builds live [`BeastsDetailView`] from owned spirit beasts and insect colonies.
#[must_use]
pub fn build_beasts_detail(session: &SessionState, db: &WorldDb) -> BeastsDetailView {
    let pid = resolve_person_id(None, session, db);
    let person = pid.and_then(|id| db.people.get(id));
    let owner_key = pid.map(|id| id.to_string()).unwrap_or_default();

    let mut beasts = Vec::new();
    for &bid in db.living() {
        let Some(b) = db.people.get(bid) else {
            continue;
        };
        if !b.is_beast || b.owner_id.as_deref() != Some(owner_key.as_str()) {
            continue;
        }
        beasts.push(BeastDto {
            entity_id: bid.to_string(),
            name: b.name.clone(),
            species: b
                .species
                .clone()
                .unwrap_or_else(|| "spirit_beast".to_owned()),
            realm_index: b.realm_index as i32,
            hatched: b.hatched.unwrap_or(true),
            active_in_combat: b.active_in_combat.unwrap_or(false),
            is_natal: b.is_natal.unwrap_or(false),
            loyalty: b.loyalty.unwrap_or(50.0),
        });
    }

    let mut colonies = Vec::new();
    if let Some(arr) = person
        .and_then(|p| p.insect_colonies.as_ref())
        .and_then(Value::as_array)
    {
        for (idx, c) in arr.iter().enumerate() {
            colonies.push(InsectColonyDto {
                colony_id: json_str(Some(c), "id").unwrap_or_else(|| format!("col_{idx}")),
                name: json_str(Some(c), "name").unwrap_or_else(|| format!("Swarm #{}", idx + 1)),
                species: json_str(Some(c), "species").unwrap_or_else(|| "spirit_insect".to_owned()),
                population: c
                    .get("population")
                    .or_else(|| c.get("count"))
                    .and_then(Value::as_i64)
                    .unwrap_or(10) as i32,
                mode: json_str(Some(c), "mode").unwrap_or_else(|| {
                    if c.get("dormant").and_then(Value::as_bool) == Some(true) {
                        "dormant".to_owned()
                    } else {
                        "breed".to_owned()
                    }
                }),
                deployed: c.get("deployed").and_then(Value::as_bool).unwrap_or(false),
                stone_substitute: c
                    .get("stone_substitute")
                    .and_then(Value::as_bool)
                    .unwrap_or(false),
            });
        }
    }

    let feed_item_ids = if owner_key.is_empty() {
        Vec::new()
    } else {
        db.items_by_owner(&owner_key)
            .iter()
            .filter_map(|iid| db.items.get(*iid))
            .filter(|it| {
                it.kind
                    .as_deref()
                    .is_some_and(|k| k.contains("core") || k.contains("herb"))
            })
            .map(|it| it.id.clone())
            .take(30)
            .collect()
    };

    BeastsDetailView {
        beasts,
        colonies,
        feed_item_ids,
    }
}

/// Builds live [`BarterDetailView`] against the nearest living peer NPC.
#[must_use]
pub fn build_barter_detail(session: &SessionState, db: &WorldDb) -> BarterDetailView {
    let pid = resolve_person_id(None, session, db);
    let self_key = pid.map(|id| id.to_string()).unwrap_or_default();
    let partner_ids: Vec<String> = db
        .living()
        .iter()
        .copied()
        .filter(|id| id.to_string() != self_key)
        .filter(|id| db.people.get(*id).is_some_and(|p| !p.is_beast))
        .take(20)
        .map(|id| id.to_string())
        .collect();
    let partner_id = partner_ids.first().cloned();
    let partner = partner_id
        .as_deref()
        .and_then(|s| s.parse::<PersonId>().ok())
        .and_then(|id| db.people.get(id));

    let map_items = |owner: &str| -> Vec<BarterItemDto> {
        db.items_by_owner(owner)
            .iter()
            .filter_map(|iid| db.items.get(*iid))
            .filter(|it| !it.bound.unwrap_or(false))
            .take(40)
            .map(|it| BarterItemDto {
                item_id: it.id.clone(),
                name: it.name.clone().unwrap_or_else(|| it.id.clone()),
                value_lt: it.value.unwrap_or(0.0),
                category: it.kind.clone().unwrap_or_else(|| "misc".to_owned()),
            })
            .collect()
    };

    BarterDetailView {
        partner_id: partner_id.clone(),
        partner_name: partner.map_or_else(|| "No Peer Available".to_owned(), |p| p.name.clone()),
        partner_ids,
        partner_attitude: partner
            .and_then(|p| p.attitude.as_ref().and_then(Value::as_i64))
            .unwrap_or(0) as i32,
        player_items: if self_key.is_empty() {
            Vec::new()
        } else {
            map_items(&self_key)
        },
        partner_items: partner_id.as_deref().map_or_else(Vec::new, map_items),
        player_balance: db.ledger.balance(&Holder::Player),
    }
}

/// Builds live [`EconomyDetailView`] with regional price spreads and Formula H conservation.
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
        .take(30)
        .map(|(mk, rec)| {
            let sid = mk.strip_prefix("mk:").unwrap_or(mk);
            let label = sect_name(db, Some(sid)).unwrap_or_else(|| mk.clone());
            let region_id = rec
                .fields
                .get("region_id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            let price_index = rec
                .fields
                .get("price_index")
                .and_then(Value::as_f64)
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

    let mut conservation = Breakdown::new("economy.ledger_conservation");
    conservation.base("economy.non_player_m", total_money_m);
    conservation.add("economy.player_purse", player_balance);
    conservation.add("economy.formula_h_gap", ledger_gap);

    EconomyDetailView {
        total_money_m,
        player_balance,
        ledger_gap,
        market_count: len_u32(db.markets.keys().filter(|k| k.starts_with("mk:s")).count()),
        sect_treasury_count: len_u32(db.sects.len()),
        spreads,
        conservation,
    }
}

/// Builds live [`PlaceDetailView`] for `place_id`.
#[must_use]
pub fn build_place_detail(place_id: &str, db: &WorldDb) -> Option<PlaceDetailView> {
    let lid = parse_prefixed_id::<PlaceId>("l", place_id.trim())?;
    let pl = db.places.get(lid)?;
    let owner_sect_id = pl
        .holder
        .as_ref()
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| pl.sect_id.clone().filter(|s| !s.is_empty()));
    let residents = db.by_place(lid);
    let residents_sample = residents
        .iter()
        .take(8)
        .filter_map(|pid| db.people.get(*pid).map(|p| p.name.clone()))
        .collect();
    let great_project_id = db
        .great_projects
        .keys()
        .find(|k| k.as_str() == pl.id.as_str())
        .cloned();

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
        resident_count: len_u32(residents.len()),
        residents_sample,
        great_project_id,
    })
}
