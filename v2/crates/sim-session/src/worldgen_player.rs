//! Player spawn, canonical `origin_homes`, starting grants, and `gia_toc` clan family seeding.

use serde_json::{Map, Value, json};
use sim_core::{EventId, GodotPcg32, IdKey, ItemId, OrdMap, PersonId, PlaceId, SectId, TieId};
use sim_data::records_entities::{PersonTechRecord, ThienPhuRecord};
use sim_data::{DataVal, EventRecord, GameData, ItemRecord, PersonRecord, TieRecord};
use sim_state::{Holder, WorldDb};

use super::worldgen_history::pick_world_name;
use super::{ELEMENTS, WORLD_START_YEAR, WorldGenOptions};

const ORIGIN_HOMES_TONG_MON: &[u32] = &[
    1110, 2, 214, 558, 5, 449, 874, 260, 9, 10, 11, 12, 13, 14, 184, 16, 17, 302, 19, 20, 21, 22,
    23, 24, 25, 193, 263, 28, 29, 230, 1262, 330, 337, 359, 361, 364, 367, 372, 376, 406, 427, 441,
    519, 423, 565, 948, 1013, 1063, 1105, 1328,
];
const ORIGIN_HOMES_TAN_TU: &[u32] = &[45, 46, 47, 48, 49, 50, 51, 52, 53, 54];
const ORIGIN_HOMES_GIA_TOC: &[u32] = &[79, 86, 57, 92, 82, 60, 66];

struct OriginCfg {
    join_sect: bool,
    start_lt: f64,
    kv_bonus: f64,
    cp_tier: String,
    herbs: Vec<(String, f64, i64)>,
}

fn parse_origin_cfg(gd: &GameData, origin_id: &str) -> OriginCfg {
    let origin = gd
        .character_attributes
        .sections
        .get("origins")
        .and_then(DataVal::as_list)
        .and_then(|l| {
            l.iter()
                .find(|o| o.get("id").and_then(DataVal::as_str) == Some(origin_id))
                .or_else(|| l.first())
        });
    let join_sect = origin
        .and_then(|o| o.get("sect")?.as_bool())
        .unwrap_or(false)
        || origin_id == "tong_mon";
    let start_lt = origin
        .and_then(|o| o.get("linh_thach")?.as_f64())
        .unwrap_or(match origin_id {
            "gia_toc" => 120.0,
            "tong_mon" => 65.0,
            _ => 30.0,
        });
    let kv_bonus = origin
        .and_then(|o| o.get("khi_van_bonus")?.as_f64())
        .unwrap_or(0.0);
    let cp_tier = origin
        .and_then(|o| o.get("cong_phap_tier")?.as_str())
        .unwrap_or("hoang")
        .to_owned();
    let herbs = origin
        .and_then(|o| o.get("starting_herbs")?.as_list())
        .map(|list| {
            list.iter()
                .map(|h| {
                    (
                        h.get("herb")
                            .and_then(DataVal::as_str)
                            .unwrap_or("ngung_khi_thao")
                            .to_owned(),
                        h.get("age").and_then(DataVal::as_f64).unwrap_or(0.0),
                        h.get("qty")
                            .and_then(DataVal::as_i64)
                            .unwrap_or(1)
                            .clamp(1, 6),
                    )
                })
                .collect()
        })
        .unwrap_or_default();
    OriginCfg {
        join_sect,
        start_lt,
        kv_bonus,
        cp_tier,
        herbs,
    }
}

fn origin_home_cids(origin_id: &str) -> &'static [u32] {
    match origin_id {
        "tong_mon" => ORIGIN_HOMES_TONG_MON,
        "gia_toc" => ORIGIN_HOMES_GIA_TOC,
        _ => ORIGIN_HOMES_TAN_TU,
    }
}

pub(super) struct PlayerSpawnArgs<'a> {
    pub(super) opts: &'a WorldGenOptions,
    pub(super) root_els: &'a Map<String, Value>,
    pub(super) all_place_ids: &'a [PlaceId],
    pub(super) place_cid_to_id: &'a OrdMap<u32, PlaceId>,
    pub(super) sect_key_to_id: &'a OrdMap<String, SectId>,
}

pub(super) fn spawn_player(
    gd: &GameData,
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    args: &PlayerSpawnArgs<'_>,
) -> Option<PersonId> {
    let PlayerSpawnArgs {
        opts,
        root_els,
        all_place_ids,
        place_cid_to_id,
        sect_key_to_id,
    } = *args;
    let pid = PersonId::from_u32(db.alloc_id("people"))?;
    let cfg = parse_origin_cfg(gd, &opts.origin_id);
    let home_pool: Vec<PlaceId> = origin_home_cids(&opts.origin_id)
        .iter()
        .filter_map(|cid| place_cid_to_id.get(cid).copied())
        .collect();
    let home_lid = if !home_pool.is_empty() {
        Some(home_pool[rng.rand_bounded(home_pool.len() as u32) as usize])
    } else {
        all_place_ids.first().copied()
    };
    let mut sect_id_opt: Option<SectId> = None;
    let mut start_place = home_lid.map(|l| format!("l{}", l.get()));
    if cfg.join_sect {
        let seat_sect = home_lid
            .and_then(|l| db.places.get(l))
            .and_then(|pl| pl.holder.as_ref().and_then(Value::as_str))
            .and_then(|s| s.parse::<SectId>().ok())
            .filter(|&sid| {
                db.sects
                    .get(sid)
                    .is_some_and(|s| s.status.as_deref() == Some("active"))
            });
        sect_id_opt = seat_sect.or_else(|| {
            let active: Vec<SectId> = sect_key_to_id
                .values()
                .copied()
                .filter(|&sid| {
                    db.sects
                        .get(sid)
                        .is_some_and(|s| s.status.as_deref() == Some("active"))
                })
                .collect();
            (!active.is_empty()).then(|| active[rng.rand_bounded(active.len() as u32) as usize])
        });
        if seat_sect.is_none()
            && let Some(sid) = sect_id_opt
        {
            start_place = db
                .sects
                .get(sid)
                .and_then(|s| s.hq_place_id.clone())
                .or(start_place);
        }
    }

    let strongest_el = ELEMENTS
        .iter()
        .copied()
        .max_by(|a, b| {
            let va = root_els.get(*a).and_then(Value::as_f64).unwrap_or(0.0);
            let vb = root_els.get(*b).and_then(Value::as_f64).unwrap_or(0.0);
            va.total_cmp(&vb)
        })
        .unwrap_or("moc");
    let start_node = gd
        .dao_do_map
        .starts
        .get(&strongest_el.to_owned())
        .or_else(|| gd.dao_do_map.starts.values().next())
        .copied();
    let starter_diag = gd
        .crafting_diagrams
        .diagrams
        .iter()
        .find(|(_, _, d)| d.grade <= 1)
        .map(|(_, _, d)| Value::String(d.id.clone()));

    let mut herb_plots = Vec::new();
    let mut plot_idx = 0usize;
    for (hid, age, qty) in &cfg.herbs {
        let mat = gd
            .items_herbs
            .herbs
            .get_by_key(hid)
            .map_or(4.0, |h| (h.mature_years * 4.0).max(1.0));
        for _ in 0..*qty {
            herb_plots
                .push(json!({"herb_id": hid, "age": age, "mature_age": mat, "ripe": *age >= mat}));
            if let Some(iid) = ItemId::from_u32(db.alloc_id("items")) {
                let (hname, hval) = gd.items_herbs.herbs.get_by_key(hid).map_or_else(
                    || (hid.clone(), 12.0),
                    |h| (h.name.clone(), h.base_value.max(1.0)),
                );
                let mut h_extras = OrdMap::new();
                h_extras.insert("plot".to_owned(), json!(plot_idx));
                h_extras.insert("age".to_owned(), json!(age));
                db.upsert_item(
                    iid,
                    ItemRecord {
                        id: iid.to_string(),
                        template_id: Some(hid.clone()),
                        name: Some(hname),
                        kind: Some("herb".to_owned()),
                        owner_id: Some(pid.to_string()),
                        qty: Some(1.0),
                        value: Some(hval),
                        extras: h_extras,
                        ..ItemRecord::default()
                    },
                );
            }
            plot_idx += 1;
        }
    }
    let mut extras = OrdMap::new();
    extras.insert(
        "origin_id".to_owned(),
        Value::String(opts.origin_id.clone()),
    );
    extras.insert(
        "storyteller_preset".to_owned(),
        Value::String(opts.storyteller_preset.clone()),
    );
    extras.insert(
        "origin_cong_phap_tier".to_owned(),
        Value::String(cfg.cp_tier.clone()),
    );
    if !herb_plots.is_empty() {
        extras.insert("herb_plots".to_owned(), Value::Array(herb_plots));
    }

    // Grant real starting `cong_phap` manual item and learn it as `main_tech`.
    let cp_tpl = gd
        .items_cong_phap
        .templates
        .iter()
        .find(|(_, _, t)| t.tier <= 1 && (t.id.contains(strongest_el) || t.tech_kind == "qi"))
        .or_else(|| gd.items_cong_phap.templates.iter().next())
        .map(|(_, _, t)| (t.id.clone(), t.name.clone(), t.tier));
    let mut techniques = OrdMap::new();
    let mut main_tech = None;
    if let Some((tid, tname, ttier)) = cp_tpl {
        main_tech = Some(tid.clone());
        techniques.insert(
            tid.clone(),
            PersonTechRecord {
                id: Some(tid.clone()),
                level: Some(1),
                source: Some("origin".to_owned()),
                ..PersonTechRecord::default()
            },
        );
        if let Some(iid) = ItemId::from_u32(db.alloc_id("items")) {
            db.upsert_item(
                iid,
                ItemRecord {
                    id: iid.to_string(),
                    template_id: Some(tid),
                    name: Some(tname),
                    kind: Some("manual".to_owned()),
                    owner_id: Some(pid.to_string()),
                    tier: Some(i64::from(ttier.max(1))),
                    qty: Some(1.0),
                    value: Some(40.0),
                    ..ItemRecord::default()
                },
            );
        }
    }
    // Grant 2 starter basic talismans.
    if let Some((_, _, tal)) = gd.crafting_talismans.talismans.iter().next()
        && let Some(iid) = ItemId::from_u32(db.alloc_id("items"))
    {
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                template_id: Some(tal.id.clone()),
                name: Some(tal.name_en.clone()),
                kind: Some("talisman".to_owned()),
                owner_id: Some(pid.to_string()),
                tier: Some(1),
                qty: Some(2.0),
                value: Some(12.0),
                ..ItemRecord::default()
            },
        );
    }

    let name = if opts.player_name.trim().is_empty() {
        "Vô Danh"
    } else {
        opts.player_name.trim()
    };
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            name: name.to_owned(),
            alive: true,
            is_player: true,
            age: 18.0,
            born_year: Some(i64::from(WORLD_START_YEAR) - 18),
            level: 1,
            level_peak: 1,
            sect_id: sect_id_opt.map(|s| s.to_string()),
            sect_rank: sect_id_opt.map(|_| "ngoai_mon".to_owned()),
            ever_joined_sect: sect_id_opt.map(|_| true),
            location_id: start_place.clone(),
            home_id: start_place.clone(),
            created_by: Some("player".to_owned()),
            power: Some(15.0),
            vitality: 1.0,
            linh_can: Some(
                json!({"elements": Value::Object(root_els.clone()), "variants": {}, "road": {}}),
            ),
            thien_phu: Some(ThienPhuRecord {
                khi_van: (55.0 + cfg.kv_bonus).clamp(10.0, 100.0),
                nghi_luc: 55.0,
                ..ThienPhuRecord::default()
            }),
            main_tech,
            techniques,
            tree_nodes: start_node.into_iter().collect(),
            known_diagrams: starter_diag.into_iter().collect(),
            abode_grade: Some(1),
            extras,
            ..PersonRecord::default()
        },
    );
    if let Some(sid) = sect_id_opt
        && let Some(sect) = db.sects.get_mut(sid)
    {
        sect.members.push(pid.to_string());
    }
    if opts.origin_id == "gia_toc" {
        spawn_clan_family(gd, db, rng, pid, start_place.as_deref());
    }
    if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(WORLD_START_YEAR),
                season: 0,
                event_type: Some("player_born".to_owned()),
                text: format!("{name} began the cultivation path."),
                people: vec![Value::String(pid.to_string())],
                places: start_place.into_iter().map(Value::String).collect(),
                ..EventRecord::default()
            },
        );
    }
    db.ledger.set_player_id_raw(Some(pid));
    db.ledger.seed_balance(&Holder::Player, cfg.start_lt);
    db.ledger.seed_balance(&Holder::Npc(pid), 0.0);
    Some(pid)
}

fn spawn_clan_family(
    gd: &GameData,
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    player_id: PersonId,
    home: Option<&str>,
) {
    for (idx, (is_f, age)) in [(false, 46.0), (true, 44.0)].into_iter().enumerate() {
        let Some(fid) = PersonId::from_u32(db.alloc_id("people")) else {
            continue;
        };
        db.upsert_person(
            fid,
            PersonRecord {
                id: fid.to_string(),
                name: pick_world_name(gd, rng, is_f, idx),
                alive: true,
                gender: Some(if is_f { "female" } else { "male" }.to_owned()),
                age,
                born_year: Some(i64::from(WORLD_START_YEAR) - age as i64),
                realm_index: 0,
                stage: 1,
                level: 2,
                level_peak: 2,
                location_id: home.map(str::to_owned),
                home_id: home.map(str::to_owned),
                created_by: Some("clan_family".to_owned()),
                vitality: 1.0,
                ..PersonRecord::default()
            },
        );
        db.ledger.seed_balance(&Holder::Npc(fid), 80.0);
        if let Some(tid) = TieId::from_u32(db.alloc_id("ties")) {
            let (lo, hi) = if player_id.get() <= fid.get() {
                (player_id, fid)
            } else {
                (fid, player_id)
            };
            db.upsert_tie(
                tid,
                TieRecord {
                    id: tid.to_string(),
                    a: lo.to_string(),
                    b: hi.to_string(),
                    pin: Some(json!({"kin": true})),
                    ..TieRecord::default()
                },
            );
        }
    }
}
