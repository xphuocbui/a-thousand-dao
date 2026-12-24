//! World geography, sects (50 active + 11 fallen), provinces, real place-to-province assignment,
//! black market hub tagging, connectivity links, and regional market seeding.

use serde_json::{Map, Value, json};
use sim_core::{IdKey, OrdMap, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::records_world::{HerbSiteRecord, ProvinceNeighbourEntry, ProvincePassEntry};
use sim_data::{DataVal, GameData, PlaceRecord, ProvinceRecord, RegionRecord, SectRecord};
use sim_state::{Holder, WorldDb};
use sim_world::economy::data_val_to_json;

#[path = "worldgen_links.rs"]
mod worldgen_links;
use worldgen_links::wire_place_links_from_provinces;
pub(super) use worldgen_links::wire_sect_hqs_and_markets;

const ELEMENTS: [&str; 5] = ["kim", "moc", "thuy", "hoa", "tho"];
pub(super) const MARKET_CLASSES: [&str; 7] = [
    "herb1",
    "ore1",
    "beast1",
    "special1",
    "pill1",
    "talisman1",
    "artifact1",
];

pub(super) struct SeededTopo {
    pub(super) all_place_ids: Vec<PlaceId>,
    pub(super) place_cid_to_id: OrdMap<u32, PlaceId>,
    pub(super) market_places_by_reg: OrdMap<RegionId, Vec<PlaceId>>,
    pub(super) places_by_reg: OrdMap<RegionId, Vec<PlaceId>>,
    pub(super) black_market_places: Vec<PlaceId>,
}

pub(super) fn f64_map_to_json(m: &OrdMap<String, f64>, skip_non_pos: bool) -> Option<Value> {
    let obj: Map<String, Value> = m
        .iter()
        .filter(|(_, v)| !skip_non_pos || **v > 0.0)
        .map(|(k, &v)| (k.clone(), json!(v)))
        .collect();
    (!obj.is_empty()).then_some(Value::Object(obj))
}

pub(super) fn push_map_vec<K: Eq + std::hash::Hash, V>(map: &mut OrdMap<K, Vec<V>>, k: K, v: V) {
    if let Some(list) = map.get_mut(&k) {
        list.push(v);
    } else {
        map.insert(k, vec![v]);
    }
}

/// Seeds all 50 active sects AND all 11 `fallen_sects` into `db.sects` (61 total, matching v1).
pub(super) fn seed_sects(gd: &GameData, db: &mut WorldDb) -> OrdMap<String, SectId> {
    let mut key_to_id = OrdMap::new();
    let cap_i = gd
        .world_generation
        .sections
        .get("sects")
        .and_then(|s| s.get("capacity_per_institution_level"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.2);

    for (_, _, st) in gd.sects.iter() {
        let Some(sid) = SectId::from_u32(db.alloc_id("sects")) else {
            continue;
        };
        let is_great = st.kind == "great";
        let treasury = st
            .initial_treasury
            .max(if is_great { 60_000.0 } else { 25_000.0 });
        let lv = if is_great { 6 } else { 3 };
        let levels = st.extra.get("levels").map(data_val_to_json).unwrap_or_else(
            || json!({"holdings": lv, "institutions": lv, "military": lv, "trade": lv}),
        );
        let inst_lv = levels
            .get("institutions")
            .and_then(Value::as_f64)
            .unwrap_or(lv as f64);
        let cap_mult = st
            .extra
            .get("capacity_mult")
            .and_then(DataVal::as_f64)
            .unwrap_or(1.0)
            .max(0.1);
        let base_cap = if is_great { 180.0 } else { 55.0 };
        let capacity = (base_cap * (1.0 + cap_i * inst_lv) * cap_mult).round();

        let accepted_variants: Vec<String> = st
            .extra
            .get("accepted_variants")
            .and_then(DataVal::as_list)
            .map(|arr| {
                let mut out = Vec::new();
                for v in arr {
                    if let Some(s) = v.as_str().map(|x| x.trim().to_ascii_lowercase())
                        && !s.is_empty()
                        && !out.contains(&s)
                    {
                        out.push(s);
                    }
                }
                out
            })
            .unwrap_or_default();
        let lineage_elements: Vec<String> = st
            .extra
            .get("lineage_elements")
            .and_then(DataVal::as_list)
            .map(|arr| {
                arr.iter()
                    .filter_map(DataVal::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_else(|| st.leans.clone());
        let recruit_by = st.extra.get("recruit_by").map(data_val_to_json);

        let mut extras = OrdMap::new();
        for k in [
            "gloss",
            "archetype",
            "marriage_policy",
            "tier",
            "lineage",
            "seat_array",
            "seat_array_density",
        ] {
            if let Some(v) = st.extra.get(&k.to_owned()) {
                extras.insert(k.to_owned(), data_val_to_json(v));
            }
        }
        let align = if st.alignment.is_empty() {
            "trung"
        } else {
            &st.alignment
        };
        db.upsert_sect(
            sid,
            SectRecord {
                id: sid.to_string(),
                key: st.key.clone(),
                name: st.name.clone(),
                name_han: (!st.name_han.is_empty()).then(|| st.name_han.clone()),
                kind: Some(st.kind.clone()),
                status: Some("active".to_owned()),
                state: Some("active".to_owned()),
                alignment: Some(align.to_owned()),
                specialty: (!st.specialty.is_empty()).then(|| st.specialty.clone()),
                doctrine: st.extra.get("doctrine").map(data_val_to_json),
                leans: st.leans.clone(),
                lineage_elements,
                accepted_variants,
                recruit_by,
                founded_year: Some(i64::from(st.founded_year)),
                loyalty: st
                    .extra
                    .get("loyalty")
                    .and_then(DataVal::as_f64)
                    .or(Some(75.0)),
                capacity: Some(capacity),
                levels: Some(levels),
                dials: Some(
                    json!({"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2}),
                ),
                attitude: Some(Value::Object(Map::new())),
                relation: Some(Value::Object(Map::new())),
                extras,
                ..SectRecord::default()
            },
        );
        db.ledger.seed_balance(&Holder::Sect(sid), treasury);
        key_to_id.insert(st.key.clone(), sid);
    }

    // Second pass: resolve `lord_id` now that every active sect has a SectId.
    for (_, _, st) in gd.sects.iter() {
        let Some(&sid) = key_to_id.get(&st.key) else {
            continue;
        };
        if let Some(lord_key) = st
            .extra
            .get("lord")
            .and_then(DataVal::as_str)
            .filter(|s| !s.is_empty())
            && let Some(&lord_sid) = key_to_id.get(&lord_key.to_owned())
            && let Some(rec) = db.sects.get_mut(sid)
        {
            rec.lord_id = Some(lord_sid.to_string());
        }
    }

    // Spawn ALL 11 fallen sects into `db.sects` (total 61 sects, matching `world_builder.gd:296-322`).
    for (_, _, fs) in gd.world_history.fallen_sects.iter() {
        if key_to_id.contains_key(&fs.key) {
            continue;
        }
        let Some(sid) = SectId::from_u32(db.alloc_id("sects")) else {
            continue;
        };
        let mut extras = OrdMap::new();
        if !fs.gloss.is_empty() {
            extras.insert("gloss".to_owned(), Value::String(fs.gloss.clone()));
        }
        if !fs.cause.is_empty() {
            extras.insert("cause".to_owned(), Value::String(fs.cause.clone()));
        }
        if !fs.ruin_slot.is_empty() {
            extras.insert("ruin_slot".to_owned(), Value::String(fs.ruin_slot.clone()));
        }
        if !fs.last_head.is_empty() {
            extras.insert("last_head".to_owned(), Value::String(fs.last_head.clone()));
        }
        if !fs.land.is_empty() {
            extras.insert("former_land".to_owned(), json!(fs.land));
        }
        db.upsert_sect(
            sid,
            SectRecord {
                id: sid.to_string(),
                key: fs.key.clone(),
                name: fs.name.clone(),
                name_han: (!fs.name_han.is_empty()).then(|| fs.name_han.clone()),
                status: Some("fallen".to_owned()),
                state: Some("fallen".to_owned()),
                founded_year: Some(i64::from(fs.founded)),
                fell_year: Some(i64::from(fs.fell)),
                hq_place_id: fs.ruin.map(|cid| format!("l{cid}")),
                extras,
                ..SectRecord::default()
            },
        );
        key_to_id.insert(fs.key.clone(), sid);
    }

    key_to_id
}

pub(super) fn seed_regions(
    gd: &GameData,
    db: &mut WorldDb,
    sect_key_to_id: &OrdMap<String, SectId>,
) -> (Vec<RegionId>, OrdMap<RegionId, SectId>) {
    let mut reg_ids = Vec::with_capacity(gd.regions.len());
    let mut holder_map = OrdMap::new();
    let pi = json!({"herb": 1.0, "ore": 1.0, "beast": 1.0, "special": 1.0, "pill": 1.0, "talisman": 1.0, "artifact": 1.0});
    for (_, _, rdef) in gd.regions.iter() {
        let Some(rid) = RegionId::from_u32(rdef.id.max(1)) else {
            continue;
        };
        let holder_sid = sect_key_to_id.get(&rdef.holder).copied();
        db.regions.insert_with_id(
            rid,
            RegionRecord {
                id: format!("r{}", rid.get()),
                name: rdef.name.clone(),
                name_han: (!rdef.name_han.is_empty()).then(|| rdef.name_han.clone()),
                gloss: (!rdef.gloss.is_empty()).then(|| rdef.gloss.clone()),
                continent_id: Some(i64::from(rdef.id)),
                holder: holder_sid.map(|s| json!(s.to_string())),
                price_index: Some(pi.clone()),
                ..RegionRecord::default()
            },
        );
        db.regions.set_next_id_floor(rid.get().saturating_add(1));
        reg_ids.push(rid);
        if let Some(sid) = holder_sid {
            holder_map.insert(rid, sid);
        }
    }
    (reg_ids, holder_map)
}

fn dominant_element(qi_map: &OrdMap<String, f64>) -> &'static str {
    ELEMENTS
        .iter()
        .copied()
        .max_by(|a, b| {
            qi_map
                .get(&(*a).to_owned())
                .copied()
                .unwrap_or(0.0)
                .total_cmp(&qi_map.get(&(*b).to_owned()).copied().unwrap_or(0.0))
        })
        .unwrap_or("tho")
}

fn ore_for_element(gd: &GameData, elem: &str) -> String {
    gd.map_resources
        .config
        .get("ore_by_element")
        .and_then(|m| m.get(elem))
        .and_then(|v| {
            v.as_str()
                .or_else(|| v.as_list().and_then(|l| l.first()?.as_str()))
        })
        .map_or_else(
            || {
                match elem {
                    "kim" => "tinh_thiet",
                    "moc" => "linh_moc_tam",
                    "thuy" => "han_ngoc",
                    "hoa" => "xich_dong",
                    _ => "huyen_hoang_thach",
                }
                .to_owned()
            },
            str::to_owned,
        )
}

/// Seeds all 705 provinces and 1,494 places using the AUTHORITATIVE `world_provinces.json`
/// `provinces[].places[].id` mapping (zero round-robin corruption!).
pub(super) fn seed_places_and_provinces(
    gd: &GameData,
    db: &mut WorldDb,
    sect_key_to_id: &OrdMap<String, SectId>,
) -> SeededTopo {
    let mut prov_key_to_id: OrdMap<String, ProvinceId> = OrdMap::new();
    let mut place_to_prov: OrdMap<u32, ProvinceId> = OrdMap::new();
    let mut seat_to_prov: OrdMap<u32, ProvinceId> = OrdMap::new();
    let mut prov_qi_by_id: OrdMap<ProvinceId, OrdMap<String, f64>> = OrdMap::new();
    let mut prov_first_by_reg: OrdMap<u32, ProvinceId> = OrdMap::new();

    for (_, _, pdef) in gd.provinces.iter() {
        let Some(prid) = ProvinceId::from_u32(pdef.id.max(1)) else {
            continue;
        };
        prov_key_to_id.insert(pdef.key.clone(), prid);
        if let Some(sp) = pdef.seat_place {
            seat_to_prov.insert(sp, prid);
            place_to_prov.insert(sp, prid);
        }
        // Authoritative place -> province mapping for ALL embedded places (`provinces[].places[]`).
        for pp in &pdef.places {
            place_to_prov.insert(pp.id, prid);
        }
        if !prov_first_by_reg.contains_key(&pdef.region_id) {
            prov_first_by_reg.insert(pdef.region_id, prid);
        }
        prov_qi_by_id.insert(prid, pdef.land_qi.clone());
    }

    for (_, _, pdef) in gd.provinces.iter() {
        let Some(prid) = ProvinceId::from_u32(pdef.id.max(1)) else {
            continue;
        };
        let neighbours: Vec<ProvinceNeighbourEntry> = pdef
            .neighbours
            .iter()
            .filter_map(|nb| {
                prov_key_to_id
                    .get(&nb.province)
                    .map(|nid| ProvinceNeighbourEntry {
                        province: format!("v{}", nid.get()),
                        border: i64::from(nb.border_tiles),
                    })
            })
            .collect();
        let pass_to: Vec<ProvincePassEntry> = pdef
            .passes_to
            .iter()
            .filter_map(|ps| {
                prov_key_to_id
                    .get(&ps.province)
                    .map(|nid| ProvincePassEntry {
                        province: format!("v{}", nid.get()),
                        share: ps.share,
                    })
            })
            .collect();
        let mut blds = Map::new();
        for b in &pdef.stats.buildings {
            blds.insert(
                b.kind.clone(),
                json!({"kind": b.kind, "name": b.name, "level": b.level, "ruined": false, "unpaid": 0}),
            );
        }
        let pop = if pdef.stats.population > 0.0 {
            pdef.stats.population
        } else if pdef.kind == "settlement" {
            10.0
        } else {
            0.0
        };
        let cap = if pdef.stats.capacity > 0.0 {
            pdef.stats.capacity
        } else {
            pop * 1.2
        };
        let mut extras = OrdMap::new();
        if !pdef.lore.is_empty() {
            extras.insert("lore".to_owned(), Value::String(pdef.lore.clone()));
        }
        if let Some(lm) = f64_map_to_json(&pdef.land, false) {
            extras.insert("land".to_owned(), lm);
        }
        if let Some(qm) = f64_map_to_json(&pdef.land_qi, false) {
            extras.insert("land_qi".to_owned(), qm);
        }
        db.provinces.insert_with_id(
            prid,
            ProvinceRecord {
                id: format!("v{}", prid.get()),
                key: pdef.key.clone(),
                name: pdef.name.clone(),
                region_id: format!("r{}", pdef.region_id),
                kind: Some(pdef.kind.clone()),
                seat_kind: Some(pdef.seat_kind.clone()),
                seat_place: pdef.seat_place.map(|sp| format!("l{sp}")),
                neighbours,
                pass_to,
                population: Some(pop),
                capacity: Some(cap),
                infra: Some(pdef.stats.infrastructure.max(100.0)),
                infra_old: Some(pdef.stats.infra_old.max(0.0)),
                access: Some(pdef.stats.access.clamp(0.1, 1.0)),
                coast: Some(Value::Bool(pdef.coast)),
                river_tiles: Some(i64::from(pdef.river_tiles)),
                road_tiles: Some(i64::from(pdef.road_tiles)),
                slots: Some(json!(pdef.stats.slots)),
                buildings: (!blds.is_empty()).then_some(Value::Object(blds)),
                main_good: (!pdef.stats.main_good.is_empty())
                    .then(|| Value::String(pdef.stats.main_good.clone())),
                secondary_goods: (!pdef.stats.secondary_goods.is_empty())
                    .then(|| pdef.stats.secondary_goods.clone()),
                own_value: f64_map_to_json(&pdef.stats.own_output, true),
                production_value: f64_map_to_json(&pdef.stats.production, true),
                p0: Some(json!({"population": pop})),
                extras,
                ..ProvinceRecord::default()
            },
        );
        db.provinces.set_next_id_floor(prid.get().saturating_add(1));
    }

    // Collect continental black market hub place IDs from `economy.json`.
    let bm_hub_cids: Vec<u32> = gd
        .economy
        .sections
        .get("black_markets")
        .and_then(|bm| bm.get("hubs"))
        .and_then(DataVal::as_list)
        .map(|list| {
            list.iter()
                .filter_map(|h| {
                    h.get("place_id")?
                        .as_i64()
                        .and_then(|v| u32::try_from(v).ok())
                })
                .collect()
        })
        .unwrap_or_else(|| vec![42, 35, 1064]);

    let mut topo = SeededTopo {
        all_place_ids: Vec::with_capacity(gd.places.len()),
        place_cid_to_id: OrdMap::new(),
        market_places_by_reg: OrdMap::new(),
        places_by_reg: OrdMap::new(),
        black_market_places: Vec::new(),
    };
    for (_, _, pldef) in gd.places.iter() {
        let Some(pl_id) = PlaceId::from_u32(pldef.id.max(1)) else {
            continue;
        };
        let prov_id_opt = place_to_prov
            .get(&pldef.id)
            .copied()
            .or_else(|| seat_to_prov.get(&pldef.id).copied())
            .or_else(|| prov_first_by_reg.get(&pldef.region_id).copied());
        let qi_src = prov_id_opt.and_then(|prid| prov_qi_by_id.get(&prid));
        let mut shares = Map::new();
        for el in ELEMENTS {
            shares.insert(
                el.to_owned(),
                json!(
                    qi_src
                        .and_then(|m| m.get(&el.to_owned()).copied())
                        .unwrap_or(20.0)
                ),
            );
        }
        let dom_el = qi_src.map_or("tho", dominant_element);
        let density_v = f64::from(pldef.density).max(0.5);
        let is_market = matches!(pldef.kind.as_str(), "great_seat" | "city" | "market");
        let (site, herb_site) = derive_real_sites(gd, pldef.kind.as_str(), dom_el, density_v);
        let mut extras = OrdMap::new();
        extras.insert("base_density".to_owned(), json!(density_v));
        if bm_hub_cids.contains(&pldef.id) {
            extras.insert("black_market_hub".to_owned(), Value::Bool(true));
            topo.black_market_places.push(pl_id);
        }
        let lore_val = gd.place_lore.get(&pldef.id.to_string()).and_then(|l| {
            if !l.look.is_empty() {
                extras.insert("look".to_owned(), Value::String(l.look.clone()));
            }
            if !l.history.is_empty() {
                extras.insert("history".to_owned(), Value::String(l.history.clone()));
            }
            if l.special {
                extras.insert("special".to_owned(), Value::Bool(true));
            }
            (!l.lore.is_empty()).then(|| Value::String(l.lore.clone()))
        });
        let pl_str = format!("l{}", pl_id.get());
        db.places.insert_with_id(
            pl_id,
            PlaceRecord {
                id: pl_str.clone(),
                name: pldef.name.clone(),
                gloss: (!pldef.gloss.is_empty()).then(|| pldef.gloss.clone()),
                former_name: (!pldef.former_name.is_empty()).then(|| pldef.former_name.clone()),
                kind: Some(pldef.kind.clone()),
                region_id: Some(format!("r{}", pldef.region_id)),
                province_id: prov_id_opt.map(|pr| format!("v{}", pr.get())),
                continent_id: Some(i64::from(pldef.id)),
                tile: Some(json!([pldef.tile[0], pldef.tile[1]])),
                density: Some(density_v),
                danger: Some(f64::from(pldef.danger).max(0.1)),
                livability: Some(f64::from(pldef.livability)),
                river: Some(Value::Bool(pldef.river)),
                coast: Some(Value::Bool(pldef.coast)),
                port: Some(Value::Bool(pldef.port)),
                holder: sect_key_to_id
                    .get(&pldef.holder)
                    .map(|s| json!(s.to_string())),
                territory: sect_key_to_id
                    .get(&pldef.territory)
                    .map(|s| json!(s.to_string())),
                hall_of: (!pldef.hall_of.is_empty()).then(|| json!(pldef.hall_of)),
                market: Some(is_market),
                bounties: Some(is_market || pldef.kind == "town"),
                array: pldef
                    .array
                    .then(|| json!({"teleport": true, "density_bonus": 0.25})),
                qi: Some(json!({"land_density": density_v, "shares": Value::Object(shares)})),
                site,
                herb_site,
                lore: lore_val,
                extras,
                ..PlaceRecord::default()
            },
        );
        db.places.set_next_id_floor(pl_id.get().saturating_add(1));
        topo.all_place_ids.push(pl_id);
        topo.place_cid_to_id.insert(pldef.id, pl_id);
        if let Some(prid) = prov_id_opt
            && let Some(pr) = db.provinces.get_mut(prid)
        {
            pr.places.push(pl_str.clone());
        }
        if let Some(rid) = RegionId::from_u32(pldef.region_id.max(1)) {
            if let Some(r) = db.regions.get_mut(rid) {
                r.places.push(pl_str);
            }
            push_map_vec(&mut topo.places_by_reg, rid, pl_id);
            if is_market {
                push_map_vec(&mut topo.market_places_by_reg, rid, pl_id);
            }
        }
    }

    wire_place_links_from_provinces(gd, db);
    topo
}

fn site_json(kind: &str, resource: &str, base: f64, res_max: f64) -> Value {
    json!({
        "kind": kind, "resource": resource, "base_output": base.round(),
        "last_output": base.round(), "reserve": res_max.round(), "reserve_max": res_max.round(),
        "worked": true, "scar": 1.0,
    })
}

fn derive_real_sites(
    gd: &GameData,
    kind: &str,
    dom_el: &str,
    density: f64,
) -> (Option<Value>, Option<HerbSiteRecord>) {
    let gs = density.clamp(0.6, 3.0);
    let site = match kind {
        "mine" => Some(("ore", ore_for_element(gd, dom_el), 14.0, 1_000.0)),
        "spirit_vein" => Some(("linh_thach", "linh_thach".to_owned(), 200.0, 4_500.0)),
        "beast_lair" => Some(("beast", "yeu_cot".to_owned(), 12.0, 800.0)),
        "hot_spring" | "lava_vent" | "lightning_wood" | "volcano" => {
            let res = if kind == "lightning_wood" {
                "loi_kich_moc"
            } else {
                "dia_hoa_tinh"
            };
            Some(("special", res.to_owned(), 8.0, 600.0))
        }
        _ => None,
    }
    .map(|(sk, res, b, rm)| site_json(sk, &res, b * gs, rm * gs));
    let herb_site =
        matches!(kind, "forest" | "peak" | "gorge" | "hot_spring" | "lake").then(|| {
            let h = gd
                .items_herbs
                .herbs
                .iter()
                .find(|(_, _, x)| x.element == dom_el)
                .map_or_else(|| "ngung_khi_thao".to_owned(), |(_, _, x)| x.id.clone());
            let base = (12.0 * gs).round();
            HerbSiteRecord {
                resource: "herb".to_owned(),
                kind: "herb".to_owned(),
                main_herb: Some(h),
                base_output: base,
                last_output: base,
                reserve: (800.0 * gs).round(),
                reserve_max: (800.0 * gs).round(),
                worked: true,
                ..HerbSiteRecord::default()
            }
        });
    (site, herb_site)
}
