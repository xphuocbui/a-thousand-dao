//! Evergreen Grand Auction lot injection (`evergreen_grand_lot`) alongside the artifact
//! market pulse (`evergreen_world_cycles.gd:1828-1934`, `RC4B-P1-13`).

use serde_json::{Value, json};
use sim_core::{AuctionId, GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, gmath};
use sim_data::{AuctionRecord, GameData, ItemRecord};
use sim_rules::text::ProseComposer;
use sim_state::WorldDb;
use sim_world::{
    auctions::{auction_owner, create_announced_auction, house_reserve_of},
    economy::v_appraised,
    tick_ctx::TickCtx,
};

use crate::events::effects_artifact::{AuthoredArtifactSpec, build_authored_artifact_item};
use crate::quests::rewards::data_val_to_json;

use super::CYCLE_GRAND_GATHERING;
use super::select::{is_place_visible_and_open, set_world_flag};
use super::state::EvergreenState;

fn pick_grand_auction_place(db: &WorldDb, lrng: &mut GodotPcg32) -> Option<PlaceId> {
    // T-041: Prefer open, visible continental Grand Venues (all 10 `kind: "market"` Grand Venues).
    let mut grand_venues: Vec<PlaceId> = db
        .places
        .iter()
        .filter(|(_, pl)| {
            is_place_visible_and_open(pl) && sim_world::auctions::is_grand_venue_place(pl)
        })
        .map(|(id, _)| id)
        .collect();
    if !grand_venues.is_empty() {
        grand_venues.sort_by(|a, b| a.cmp_numeric(*b));
        let idx = lrng.rand_bounded(grand_venues.len() as u32) as usize;
        return Some(grand_venues[idx]);
    }
    let mut with_holder: Vec<PlaceId> = db
        .places
        .iter()
        .filter(|(_, pl)| {
            is_place_visible_and_open(pl)
                && pl
                    .holder
                    .as_ref()
                    .and_then(Value::as_str)
                    .is_some_and(|s| !s.is_empty())
        })
        .map(|(id, _)| id)
        .collect();
    if with_holder.is_empty() {
        with_holder = db
            .places
            .iter()
            .filter(|(_, pl)| is_place_visible_and_open(pl))
            .map(|(id, _)| id)
            .collect();
    }
    if with_holder.is_empty() {
        with_holder = db.places.iter().map(|(id, _)| id).collect();
    }
    if with_holder.is_empty() {
        return None;
    }
    with_holder.sort_by(|a, b| a.cmp_numeric(*b));
    let idx = lrng.rand_bounded(with_holder.len() as u32) as usize;
    Some(with_holder[idx])
}

/// Injects prestige `evergreen_grand_lot` items into an announced auction at `place_key`
/// (reusing an upcoming announced auction or creating one) with zero MoneyLedger minting.
fn inject_grand_auction_lots(
    db: &mut WorldDb,
    place_id: Option<PlaceId>,
    place_key: &str,
    count: u32,
    ctx: &TickCtx,
) -> (String, usize) {
    let fire_season = ctx.abs_season + 4;
    let existing_aid = db
        .auctions
        .iter()
        .find(|(_, a)| {
            a.status == "announced"
                && a.fire_season >= ctx.abs_season
                && (place_key.is_empty() || a.place_id == place_key)
        })
        .map(|(aid, _)| aid);

    let aid = if let Some(found) = existing_aid {
        found
    } else if !place_key.is_empty()
        && let Some(created_id) =
            create_announced_auction(db, place_key, ctx.abs_season, fire_season, 4, ctx.seed)
        && let Some(parsed) = sim_state::parse_prefixed_id::<AuctionId>("c", &created_id)
    {
        parsed
    } else {
        let raw_aid = db.alloc_id("auctions");
        let Some(new_aid) = AuctionId::from_u32(raw_aid) else {
            return (String::new(), 0);
        };
        let (pname, pkind, reg_id, holder_id, is_great_seat, gv_meta) =
            place_id.and_then(|id| db.places.get(id)).map_or_else(
                || {
                    (
                        "Trung Châu".to_owned(),
                        "market".to_owned(),
                        String::new(),
                        String::new(),
                        false,
                        None,
                    )
                },
                |pl| {
                    let kind = pl.kind.clone().unwrap_or_else(|| "market".to_owned());
                    let is_gs = kind == "great_seat"
                        || sim_world::auctions::grand_venue_cfg_for_place(pl)
                            .is_some_and(|v| v.flagship);
                    (
                        pl.name.clone(),
                        kind,
                        pl.region_id.clone().unwrap_or_default(),
                        pl.holder
                            .as_ref()
                            .and_then(Value::as_str)
                            .unwrap_or("")
                            .to_owned(),
                        is_gs,
                        sim_world::auctions::grand_venue_for_place(pl),
                    )
                },
            );
        let (grand_venue_id, spec_cats, sealed_screen) = gv_meta.unwrap_or((-1, Vec::new(), false));
        let mk_id = crate::quests::stage_items::resolve_active_market_fallback(
            db,
            (!place_key.is_empty()).then_some(place_key),
        )
        .unwrap_or_default();
        db.upsert_auction(
            new_aid,
            AuctionRecord {
                id: format!("c{raw_aid}"),
                year: fire_season / 4,
                season: gmath::posmod(fire_season, 4),
                status: "announced".to_owned(),
                announce_season: ctx.abs_season,
                fire_season,
                settled_season: None,
                place_id: place_key.to_owned(),
                place_kind: pkind,
                place_name: pname,
                region_id: reg_id,
                market_sect_id: mk_id,
                holder_sect_id: holder_id,
                grand_venue_id,
                is_great_seat,
                sealed_screen,
                specialty_categories: spec_cats.into_iter().map(Value::String).collect(),
                _next_lot_seq: 0,
                eval_cache: None,
                live_state: Some(json!({})),
                lots: Vec::new(),
                resolved_lots: Vec::new(),
                extras: OrdMap::new(),
            },
        );
        new_aid
    };

    let Some((auc_id_str, mut lot_seq)) = db
        .auctions
        .get(aid)
        .map(|a| (a.id.clone(), a._next_lot_seq.max(a.lots.len() as i64)))
    else {
        return (String::new(), 0);
    };
    let owner_key = auction_owner(&auc_id_str);
    let mut new_lots = Vec::with_capacity(2);
    let cached = crate::data_cache::get_cached_story_data();
    let gd: Option<&GameData> = cached.as_deref().map(|c| &c.facts.rules);
    let mut lot_rng = GodotPcg32::keyed(
        ctx.seed,
        &format!("evergreen_grand_lots:{}:{count}", ctx.abs_season),
    );
    let lot_specs: [(Option<ItemId>, f64); 2] = [
        (
            mint_grand_auction_artifact(
                db,
                gd,
                &mut lot_rng,
                &owner_key,
                &auc_id_str,
                count,
                800.0,
            ),
            800.0,
        ),
        (
            mint_grand_auction_treasure(
                db,
                gd,
                &mut lot_rng,
                &owner_key,
                &auc_id_str,
                count,
                1_200.0,
            ),
            1_200.0,
        ),
    ];
    for (iid_opt, base_val) in lot_specs {
        let Some(iid) = iid_opt else {
            continue;
        };
        let v_app = db
            .items
            .get(iid)
            .map_or(base_val as i64, v_appraised)
            .max(base_val as i64);
        let reserve = house_reserve_of(v_app);
        lot_seq += 1;
        new_lots.push(json!({
            "lot_id": format!("lot_{lot_seq}"),
            "item_id": iid.to_string(),
            "consignor_id": "",
            "consignor_sect_id": "",
            "source": "house",
            "v_appraised": v_app,
            "reserve": reserve,
            "listing_fee": 0,
            "reserved_listing_fee": 0,
            "escrow_held": false,
            "hammer": 0,
            "winner_id": "",
            "status": "pending",
            "evergreen_grand_lot": true,
        }));
    }

    let total_lots = if let Some(auc) = db.auctions.get_mut(aid) {
        auc.lots.extend(new_lots);
        auc._next_lot_seq = lot_seq;
        auc.extras
            .insert("evergreen_grand_auction".to_owned(), Value::Bool(true));
        auc.extras
            .insert("evergreen_grand_lot".to_owned(), Value::Bool(true));
        auc.extras
            .insert("evergreen_cycle_index".to_owned(), json!(count + 1));
        auc.lots.len()
    } else {
        0
    };
    (auc_id_str, total_lots)
}

/// Mints a real stat-bearing artifact lot for Evergreen Grand Auctions (`RC16-4B-P3-02` `[P1-Impact]`).
fn mint_grand_auction_artifact(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    rng: &mut GodotPcg32,
    owner_key: &str,
    auc_id_str: &str,
    count: u32,
    floor_val: f64,
) -> Option<ItemId> {
    let tmp_owner = PersonId::from_u32(1)?;
    let spec = AuthoredArtifactSpec {
        tier: Some(3),
        grade: Some(3),
        ..AuthoredArtifactSpec::default()
    };
    let iid = build_authored_artifact_item(db, gd, rng, tmp_owner, &spec, 3)?;
    let _ = db.set_item_owner(iid, Some(owner_key.to_owned()));
    if let Some(it) = db.items.get_mut(iid) {
        it.rarity = Some(4);
        it.value = Some(it.value.unwrap_or(0.0).max(floor_val));
        it.consigned = Some(true);
        it.consignor_id = None;
        it.consigned_auction_id = Some(auc_id_str.to_owned());
        it.extras
            .insert("evergreen_grand_lot".to_owned(), Value::Bool(true));
        it.extras
            .insert("evergreen_cycle_index".to_owned(), json!(count + 1));
    }
    Some(iid)
}

/// Mints a real template-backed high-rarity treasure lot for Evergreen Grand Auctions (`RC16-4B-P3-02` `[P1-Impact]`).
fn mint_grand_auction_treasure(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    rng: &mut GodotPcg32,
    owner_key: &str,
    auc_id_str: &str,
    count: u32,
    floor_val: f64,
) -> Option<ItemId> {
    let iid = ItemId::from_u32(db.alloc_id("items"))?;
    let picked = gd.and_then(|d| {
        let all: Vec<_> = d.items_treasures.iter().map(|(_, _, tr)| tr).collect();
        if all.is_empty() {
            return None;
        }
        let high: Vec<_> = all.iter().copied().filter(|tr| tr.rarity >= 4).collect();
        let pool = if high.is_empty() { all } else { high };
        Some(pool[rng.rand_bounded(pool.len() as u32) as usize].clone())
    });
    let mut i_extras = OrdMap::new();
    i_extras.insert("evergreen_grand_lot".to_owned(), Value::Bool(true));
    i_extras.insert("evergreen_cycle_index".to_owned(), json!(count + 1));
    let (tpl_id, name, rarity, effects, val) = if let Some(tr) = picked {
        let eff_map: serde_json::Map<String, Value> = tr
            .effect
            .iter()
            .map(|(k, v)| (k.clone(), data_val_to_json(v)))
            .collect();
        let eff_val = (!eff_map.is_empty()).then_some(Value::Object(eff_map));
        (
            Some(tr.id),
            tr.name,
            i64::from(tr.rarity.max(4)),
            eff_val,
            tr.base_value.max(floor_val),
        )
    } else {
        (
            None,
            format!("Thái Cổ Linh Châu #{}", count + 2),
            5,
            None,
            floor_val,
        )
    };
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(owner_key.to_owned()),
            kind: Some("treasure".to_owned()),
            template_id: tpl_id,
            name: Some(name),
            rarity: Some(rarity),
            tier: Some(3),
            grade: Some(3),
            effects,
            qty: Some(1.0),
            value: Some(val),
            consigned: Some(true),
            consignor_id: None,
            consigned_auction_id: Some(auc_id_str.to_owned()),
            extras: i_extras,
            ..ItemRecord::default()
        },
    );
    Some(iid)
}

/// Mints a real stat-bearing, localized Great Sect Tournament champion medallion (`RC16-4B-P3-02` `[P1-Impact]`).
pub(super) fn mint_tournament_champion_relic(
    db: &mut WorldDb,
    player_id: PersonId,
    player_realm: i64,
    host_sect_id: &str,
    host_sect_name: &str,
    cycle_index: u64,
    year: i32,
) -> String {
    let player_name = db
        .people
        .get(player_id)
        .map_or_else(|| player_id.to_string(), |p| p.name.clone());
    let cached = crate::data_cache::get_cached_story_data();
    let gd: Option<&GameData> = cached.as_deref().map(|c| &c.facts.rules);
    let seed = db
        .world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("seed"))
        .and_then(Value::as_u64)
        .unwrap_or(0);
    let mut rng = GodotPcg32::keyed(
        seed,
        &format!("eg_trn_relic:{player_id}:{cycle_index}:{year}"),
    );
    let tier = player_realm.clamp(0, 4);
    let grade = (1 + tier / 2).min(2);
    let name_en = format!("Champion Medallion — {host_sect_name}");
    let name_vi = format!("Khôi Thủ Lệnh Bài — {host_sect_name}");
    let spec = AuthoredArtifactSpec {
        tier: Some(tier),
        grade: Some(grade),
        name_en: Some(&name_en),
        name_vi: Some(&name_vi),
        ..AuthoredArtifactSpec::default()
    };
    let Some(iid) = build_authored_artifact_item(db, gd, &mut rng, player_id, &spec, tier) else {
        return String::new();
    };
    let floor_val = 120.0 * (1.0 + tier as f64);
    if let Some(it) = db.items.get_mut(iid) {
        it.name = Some(name_en);
        it.name_key = Some("ui.evergreen.tournament_relic_name".to_owned());
        it.name_params = Some(json!({ "host": host_sect_name }));
        it.value = Some(it.value.unwrap_or(0.0).max(floor_val));
        it.extras
            .insert("tournament_relic".to_owned(), Value::Bool(true));
        it.extras
            .insert("tournament_cycle_index".to_owned(), json!(cycle_index));
        it.extras.insert("tournament_year".to_owned(), json!(year));
        it.extras.insert(
            "tournament_host_sect_id".to_owned(),
            Value::String(host_sect_id.to_owned()),
        );
        let prov = format!(
            "Awarded to {player_name} as Champion of the {host_sect_name} Great Sect Tournament (Year {year})."
        );
        let prov_params = json!({ "actor": player_name, "host": host_sect_name, "year": year });
        it.extras
            .insert("provenance".to_owned(), Value::String(prov));
        it.extras.insert(
            "provenance_key".to_owned(),
            Value::String("ui.evergreen.tournament_relic_provenance".to_owned()),
        );
        it.extras
            .insert("provenance_params".to_owned(), prov_params.clone());
        it.extras.insert(
            "text_key".to_owned(),
            Value::String("ui.evergreen.tournament_relic_provenance".to_owned()),
        );
        it.extras.insert("text_params".to_owned(), prov_params);
    }
    iid.to_string()
}

/// Resolves the host market sect ID (`"s<N>"`) for a Grand Auction venue (`IC-W15-M2-09`, `RC15-4B-P3-09`).
fn resolve_grand_auction_venue_sect(
    db: &WorldDb,
    place_id: Option<PlaceId>,
    place_key: &str,
) -> String {
    if let Some(pl) = place_id.and_then(|id| db.places.get(id)) {
        if let Some(reg_id) = pl.region_id.as_deref().filter(|s| !s.is_empty())
            && let Some(mk_sect) = db
                .regions
                .iter()
                .find(|(_, r)| r.id == reg_id)
                .and_then(|(_, r)| r.holder.as_ref().and_then(Value::as_str))
                .filter(|s| !s.is_empty())
        {
            return mk_sect.to_owned();
        }
        if let Some(holder) = pl
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
        {
            return holder.to_owned();
        }
    }
    crate::quests::stage_items::resolve_active_market_fallback(
        db,
        (!place_key.is_empty()).then_some(place_key),
    )
    .unwrap_or_default()
}

/// Triggers an Evergreen Grand Auction: applies the artifact market pulse AND injects real
/// announced `evergreen_grand_lot` lot(s) into `db.auctions` (`RC4B-P1-13`).
pub(super) fn trigger_grand_auction(
    db: &mut WorldDb,
    st: &mut EvergreenState,
    count: u32,
    lrng: &mut GodotPcg32,
    ctx: &TickCtx,
) -> (String, String, Vec<String>) {
    let place_id = pick_grand_auction_place(db, lrng);
    let pname = place_id
        .and_then(|id| db.places.get(id))
        .map_or_else(|| "Trung Châu".to_owned(), |p| p.name.clone());
    let place_key = place_id
        .map(|p| format!("l{}", p.as_u32()))
        .unwrap_or_default();
    let venue_sect = resolve_grand_auction_venue_sect(db, place_id, &place_key);
    let mut shock_spec = json!({
        "good_kind": "artifact",
        "delta": 0.25,
        "duration_seasons": 4,
        "source": "grand_auction",
    });
    if !venue_sect.is_empty()
        && let Some(obj) = shock_spec.as_object_mut()
    {
        obj.insert("sect".to_owned(), Value::String(venue_sect));
    }
    crate::scripted::apply_market_shock_val(db, &shock_spec, ctx.abs_season);
    let (auction_id, lot_count) = inject_grand_auction_lots(db, place_id, &place_key, count, ctx);
    let expires = ctx.abs_season + 4;
    let existing_ga = db
        .event_store
        .get_flag("flag:world|evergreen_grand_auction_active")
        .and_then(|f| f.expires_season)
        .unwrap_or(-1);
    set_world_flag(
        db,
        "evergreen_grand_auction_active",
        existing_ga.max(expires),
    );
    st.active_cycles.push(json!({
        "cycle_id": CYCLE_GRAND_GATHERING,
        "kind": "grand_auction",
        "place_id": place_key,
        "auction_id": auction_id,
        "lot_count": lot_count,
        "expires_season": expires,
    }));
    let (vi, en) = ProseComposer::compose_evergreen(
        &format!("auc:{count}"),
        "grand_auction",
        &pname,
        ctx.year,
    );
    let places = (!place_key.is_empty())
        .then_some(vec![place_key])
        .unwrap_or_default();
    (vi, en, places)
}
