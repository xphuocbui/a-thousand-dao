//! Player spawn, canonical `origin_homes`, starting grants, and `gia_toc` clan family seeding.

use std::sync::Arc;

use serde_json::{Map, Value, json};
use sim_core::{EventId, GodotPcg32, IdKey, ItemId, OrdMap, PersonId, PlaceId, SectId, TieId};
use sim_data::records_entities::PersonTechRecord;
use sim_data::{DataVal, EventRecord, GameData, ItemRecord, PersonRecord, TieRecord};
use sim_rules::dao::allocator::{AllocatorConfig, AllocatorInput, allocate_npc};
use sim_rules::dao::tree::DaoDoGraph;
use sim_state::{Holder, SessionState, WorldDb};
use sim_world::build_gen::{
    BuildGenCache, BuildGenEnv, build_alloc_profile, generate_npc_build_cached, refresh_power,
    refresh_power_with_cache,
};

use super::worldgen_cast_builds::{
    attune_npc_natal, build_tech_def_from_template, roll_thien_phu_6,
};
use super::worldgen_history::pick_world_name;
use super::worldgen_npc_builds::{build_focus_tokens, root_state_of};
use super::worldgen_relics::OrdinaryArtifactPools;
use super::worldgen_topo::worldgen_links::start_year_and_spy;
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

fn origin_home_cids<'a>(gd: &'a GameData, origin_id: &str) -> &'a [u32] {
    if let Some(ids) = gd
        .world_map_meta
        .origin_homes
        .get(&origin_id.to_owned())
        .filter(|v| !v.is_empty())
    {
        return ids.as_slice();
    }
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
    let home_pool: Vec<PlaceId> = origin_home_cids(gd, &opts.origin_id)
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
        .map(|(_, _, d)| json!({"id": d.id, "level": 1}));

    // Spawn canonical item-backed planted herbs with `age` in years (`game_session.gd:732-738`).
    let mut plot_idx: usize = 0;
    for (hid, age_years, qty) in &cfg.herbs {
        let hdef = gd.items_herbs.herbs.get_by_key(hid);
        let h_name = hdef.map_or_else(|| hid.clone(), |h| h.name.clone());
        let h_val = hdef.map_or(10.0, |h| h.base_value.max(1.0));
        let h_rar = hdef.map_or(1, |h| i64::from(h.rarity.max(1)));
        let h_el = hdef.and_then(|h| (!h.element.is_empty()).then(|| h.element.clone()));
        for _ in 0..*qty {
            if let Some(iid) = ItemId::from_u32(db.alloc_id("items")) {
                db.upsert_item(
                    iid,
                    ItemRecord {
                        id: iid.to_string(),
                        template_id: Some(hid.clone()),
                        name: Some(h_name.clone()),
                        kind: Some("herb".to_owned()),
                        owner_id: Some(pid.to_string()),
                        qty: Some(1.0),
                        age: Some(*age_years),
                        plot: Some(json!(plot_idx)),
                        value: Some(h_val),
                        rarity: Some(h_rar),
                        element: h_el.clone(),
                        ..ItemRecord::default()
                    },
                );
            }
            plot_idx += 1;
        }
    }
    let mut extras = OrdMap::new();
    extras.insert(
        "storyteller_preset".to_owned(),
        Value::String(opts.storyteller_preset.clone()),
    );
    extras.insert(
        "origin_cong_phap_tier".to_owned(),
        Value::String(cfg.cp_tier.clone()),
    );

    // Grant real starting `cong_phap` manual matching `tech_kind == "main"`, `cp_tier`, and root element.
    let target_tier: u32 = match cfg.cp_tier.as_str() {
        "huyen" => 1,
        "dia" => 2,
        "thien" => 3,
        _ => 0,
    };
    let matches_el = |t: &sim_data::CongPhapTemplateDef| {
        t.names
            .as_list()
            .is_some_and(|l| l.iter().any(|v| v.as_str() == Some(strongest_el)))
    };
    let cp_tpl = gd
        .items_cong_phap
        .templates
        .iter()
        .find(|(_, _, t)| t.tech_kind == "main" && t.tier == target_tier && matches_el(t))
        .or_else(|| {
            gd.items_cong_phap
                .templates
                .iter()
                .find(|(_, _, t)| t.tech_kind == "main" && t.tier == target_tier)
        })
        .or_else(|| {
            gd.items_cong_phap
                .templates
                .iter()
                .find(|(_, _, t)| t.tech_kind == "main" && matches_el(t))
        })
        .or_else(|| {
            gd.items_cong_phap
                .templates
                .iter()
                .find(|(_, _, t)| t.tech_kind == "main")
        })
        .or_else(|| gd.items_cong_phap.templates.iter().next())
        .map(|(_, _, t)| t);
    let mut techniques = OrdMap::new();
    let mut main_tech = None;
    if let Some(tpl) = cp_tpl {
        let tid = tpl.id.clone();
        main_tech = Some(tid.clone());
        let def = Arc::new(build_tech_def_from_template(gd, tpl, false));
        techniques.insert(
            tid.clone(),
            PersonTechRecord {
                id: Some(tid.clone()),
                level: Some(1),
                layer: Some(1),
                mastery: Some(0.0),
                seal_seasons: Some(0),
                source: Some("origin".to_owned()),
                def: Some(def),
                ..PersonTechRecord::default()
            },
        );
        if let Some(iid) = ItemId::from_u32(db.alloc_id("items")) {
            db.upsert_item(
                iid,
                ItemRecord {
                    id: iid.to_string(),
                    template_id: Some(tid),
                    name: Some(tpl.name.clone()),
                    kind: Some("cong_phap".to_owned()),
                    owner_id: Some(pid.to_string()),
                    tier: Some(i64::from(tpl.tier)),
                    qty: Some(1.0),
                    value: Some(40.0),
                    ..ItemRecord::default()
                },
            );
        }
    }
    // Grant 2 starter tier-0 basic talismans priced via `talisman_tier_value_gd` (`RC14-5B-20`).
    if let Some((_, _, tal)) = gd.crafting_talismans.talismans.iter().next()
        && let Some(iid) = ItemId::from_u32(db.alloc_id("items"))
    {
        let tal_name = if !tal.name.is_empty() {
            tal.name.clone()
        } else {
            tal.name_en.clone()
        };
        let tal_val = sim_rules::crafting::talismans::talisman_tier_value_gd(gd, &tal.id, 0, false)
            .unwrap_or(10) as f64;
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                template_id: Some(tal.id.clone()),
                name: Some(tal_name),
                name_en: (!tal.name_en.is_empty()).then(|| tal.name_en.clone()),
                kind: Some("talisman".to_owned()),
                owner_id: Some(pid.to_string()),
                element: (!tal.element.is_empty()).then(|| tal.element.clone()),
                tier: Some(0),
                qty: Some(2.0),
                value: Some(tal_val),
                ..ItemRecord::default()
            },
        );
    }

    let name = if opts.player_name.trim().is_empty() {
        "Vô Danh"
    } else {
        opts.player_name.trim()
    };
    let start_cfg = gd.character_attributes.sections.get("start");
    let start_age = start_cfg
        .and_then(|s| s.get("age").and_then(DataVal::as_f64))
        .unwrap_or(16.0);
    let start_tree_pts = start_cfg
        .and_then(|s| s.get("tree_points").and_then(DataVal::as_i64))
        .unwrap_or(2);
    let female_chance = gd
        .world_generation
        .sections
        .get("people")
        .and_then(|p| p.get("female_chance"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.4)
        .clamp(0.0, 1.0);
    let player_gender = if f64::from(rng.randf()) < female_chance {
        "female"
    } else {
        "male"
    };
    let mut tp = roll_thien_phu_6(gd, rng);
    tp.khi_van = (tp.khi_van + cfg.kv_bonus).clamp(1.0, 100.0);
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            name: name.to_owned(),
            gender: Some(player_gender.to_owned()),
            alive: true,
            is_player: true,
            origin: Some(opts.origin_id.clone()),
            birth_mode: Some("thien_dinh".to_owned()),
            age: start_age,
            born_year: Some(i64::from(WORLD_START_YEAR) - start_age as i64),
            level: 1,
            level_peak: 1,
            tree_points: Some(start_tree_pts),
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
            thien_phu: Some(tp),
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

/// Seeds the oracle `MapKnowledge.start` baseline for a new embodied player: overview places,
/// famous sites, the home region and the signposts at the start (`IC-W15-M3-INT-01`).
pub(crate) fn seed_initial_map_knowledge(
    db: &mut WorldDb,
    session: &mut SessionState,
    gd: Option<&GameData>,
    pid: PersonId,
) {
    crate::ticker::helpers_state::seed_initial_map_knowledge(db, session, gd, pid);
}

fn spawn_clan_family(
    gd: &GameData,
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    player_id: PersonId,
    home: Option<&str>,
) {
    let mut parent_ids: [Option<PersonId>; 2] = [None, None];
    for (idx, (is_f, age)) in [(false, 46.0), (true, 44.0)].into_iter().enumerate() {
        let Some(fid) = PersonId::from_u32(db.alloc_id("people")) else {
            continue;
        };
        parent_ids[idx] = Some(fid);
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
                linh_can: Some(
                    json!({"elements": {ELEMENTS[rng.rand_bounded(5) as usize]: 55.0}, "variants": {}, "road": {}}),
                ),
                thien_phu: Some(roll_thien_phu_6(gd, rng)),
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
    if let Some(player) = db.people.get_mut(player_id) {
        if let Some(father) = parent_ids[0] {
            player.parent_id = Some(father.to_string());
        }
        if let Some(mother) = parent_ids[1] {
            player.co_parent_id = Some(mother.to_string());
        }
    }
}

/// Context for [`allocate_cast_leftover_tree`].
pub(super) struct CastLeftoverAllocCtx<'a> {
    pub(super) gd: &'a GameData,
    pub(super) graph: &'a DaoDoGraph,
    pub(super) alloc_cfg: &'a AllocatorConfig,
    pub(super) build_cache: Option<&'a BuildGenCache>,
    pub(super) pid: PersonId,
    pub(super) gear_item_ids: &'a [String],
    pub(super) authored_beast_count: usize,
    pub(super) start_hint: Option<&'a str>,
    pub(super) seed_key: &'a str,
}

/// Allocates leftover `rec.tree_points` for an authored cast build with full `AllocProfile`
/// (`is_authored_cast = true`, `PROF_FORBID_KEYSTONES`, `PROF_MULTI_COMPANION`, gear/arts/skills, `RC14-5B-07`).
pub(super) fn allocate_cast_leftover_tree(
    rec: &mut PersonRecord,
    db: &mut WorldDb,
    ctx: &CastLeftoverAllocCtx<'_>,
) {
    let CastLeftoverAllocCtx {
        gd,
        graph,
        alloc_cfg,
        build_cache,
        pid,
        gear_item_ids,
        authored_beast_count,
        start_hint,
        seed_key,
    } = *ctx;
    let leftover = rec.tree_points.unwrap_or(0).max(0);
    if leftover <= 0 {
        return;
    }
    let root = root_state_of(rec.linh_can.as_ref());
    if rec.tree_nodes.is_empty()
        && let Some(start_nid) = graph.npc_start(&root, &alloc_cfg.variant_meta)
    {
        rec.tree_nodes.push(start_nid);
    }
    let mut initial_caps: Vec<u32> = rec
        .capabilities
        .as_ref()
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|v| v.as_u64().map(|u| u as u32))
                .collect()
        })
        .unwrap_or_default();
    for &nid in &rec.tree_nodes {
        if let Some(c) = graph.node(nid).and_then(|nd| nd.cap).filter(|&c| c > 0)
            && !initial_caps.contains(&c)
        {
            initial_caps.push(c);
        }
    }
    if !initial_caps.is_empty() {
        rec.capabilities = Some(Value::Array(
            initial_caps
                .iter()
                .map(|&c| Value::from(u64::from(c)))
                .collect(),
        ));
    }
    let mut tmp_rec = rec.clone();
    tmp_rec.created_by = Some("cast".to_owned());
    if !gear_item_ids.is_empty() {
        tmp_rec.equipped = Some(Value::Array(
            gear_item_ids.iter().cloned().map(Value::String).collect(),
        ));
    }
    while tmp_rec.beasts.len() < authored_beast_count {
        let idx = tmp_rec.beasts.len();
        tmp_rec.beasts.push(Value::String(format!("__cast_b{idx}")));
    }
    let op_cap = alloc_cfg.op_cap.max(500);
    let mut rng = GodotPcg32::keyed_str(seed_key);
    let plan = if let Some(cache) = build_cache {
        let prev = db.people.get(pid).cloned();
        db.upsert_person(pid, tmp_rec);
        let env = BuildGenEnv { graph, gd, cache };
        let built_plan = generate_npc_build_cached(db, pid, env, leftover as u32, op_cap, &mut rng)
            .map(|b| b.plan);
        if let Some(prev_rec) = prev {
            db.upsert_person(pid, prev_rec);
        } else {
            db.upsert_person(pid, rec.clone());
        }
        let Some(p) = built_plan else {
            return;
        };
        p
    } else {
        let realm_u = rec.realm_index.max(0) as u32;
        let profile = build_alloc_profile(db, &tmp_rec, graph, gd, true);
        let focus = build_focus_tokens(gd, rec, start_hint, Some(graph));
        let input = AllocatorInput {
            initial_open: rec.tree_nodes.clone(),
            tree_points: leftover as u32,
            realm_index: realm_u,
            initial_caps,
            root,
            focus,
            profile,
            op_cap_override: Some(op_cap),
        };
        allocate_npc(graph, alloc_cfg, &input, &mut rng)
    };
    let mut opened_cost = 0_i64;
    for &nid in &plan.opened {
        if !rec.tree_nodes.contains(&nid) {
            rec.tree_nodes.push(nid);
            if !graph.start_of.contains_key(&nid) {
                opened_cost += 1;
            }
        }
    }
    if !plan.road_final.is_empty() {
        let mut lc = match rec.linh_can.take() {
            Some(Value::Object(m)) => m,
            _ => Map::new(),
        };
        let mut road = match lc.remove("road") {
            Some(Value::Object(m)) => m,
            _ => Map::new(),
        };
        for (k, &v) in plan.road_final.iter() {
            road.insert(k.clone(), json!(v));
        }
        lc.insert("road".to_owned(), Value::Object(road));
        rec.linh_can = Some(Value::Object(lc));
    }
    if !plan.new_caps.is_empty() {
        let mut caps = match rec.capabilities.take() {
            Some(Value::Array(arr)) => arr,
            _ => Vec::new(),
        };
        for &cid in &plan.new_caps {
            let cid_u = u64::from(cid);
            if !caps.iter().any(|v| v.as_u64() == Some(cid_u)) {
                caps.push(Value::from(cid_u));
            }
        }
        rec.capabilities = Some(Value::Array(caps));
    }
    rec.tree_points = Some((leftover - opened_cost).max(0));
}

/// Allocates a Dao Do build, attunes R2+ Natal Treasure, and refreshes geometric `power`
/// for an ordinary or stand-in NPC (`RC14-5B-08`, `RC14-5B-26`).
pub(crate) fn finalize_ordinary_npc_build(
    db: &mut WorldDb,
    pid: PersonId,
    gd: &GameData,
    art_pools: &OrdinaryArtifactPools,
    dao_graph: Option<&DaoDoGraph>,
    build_cache: Option<&BuildGenCache>,
    seed: u64,
) {
    let Some((graph, cache)) = dao_graph.zip(build_cache) else {
        let _ = refresh_power(db, pid, gd);
        return;
    };
    let (pts, realm_idx) = match db.people.get(pid) {
        Some(p) => (p.tree_points.unwrap_or(0).max(0) as u32, p.realm_index),
        None => return,
    };
    let mut got_power = false;
    if pts > 0 {
        let op_cap: u32 = match realm_idx {
            0 => 160,
            1 => 360,
            2 => 720,
            _ => 1_400,
        };
        let mut brng = GodotPcg32::keyed_str(&format!("{seed}:ord_build:{pid}"));
        let env = BuildGenEnv { graph, gd, cache };
        if let Some(built) = generate_npc_build_cached(db, pid, env, pts, op_cap, &mut brng)
            && let Some(p) = db.people.get_mut(pid)
        {
            let mut opened_cost = 0_i64;
            for &nid in &built.plan.opened {
                if !p.tree_nodes.contains(&nid) {
                    p.tree_nodes.push(nid);
                    if !graph.start_of.contains_key(&nid) {
                        opened_cost += 1;
                    }
                }
            }
            if !built.plan.road_final.is_empty() {
                let mut lc = match p.linh_can.take() {
                    Some(Value::Object(m)) => m,
                    _ => Map::new(),
                };
                let mut road = match lc.remove("road") {
                    Some(Value::Object(m)) => m,
                    _ => Map::new(),
                };
                for (k, &v) in built.plan.road_final.iter() {
                    road.insert(k.clone(), json!(v));
                }
                lc.insert("road".to_owned(), Value::Object(road));
                p.linh_can = Some(Value::Object(lc));
            }
            if !built.plan.new_caps.is_empty() {
                let mut caps = match p.capabilities.take() {
                    Some(Value::Array(arr)) => arr,
                    _ => Vec::new(),
                };
                for &cid in &built.plan.new_caps {
                    let cid_u = u64::from(cid);
                    if !caps.iter().any(|v| v.as_u64() == Some(cid_u)) {
                        caps.push(Value::from(cid_u));
                    }
                }
                p.capabilities = Some(Value::Array(caps));
            }
            if !built.picked_masteries.is_empty() {
                let mut mast = match p.dao_do_masteries.take() {
                    Some(Value::Object(m)) => m,
                    _ => Map::new(),
                };
                for (cid, mid) in built.picked_masteries.iter() {
                    mast.insert(cid.to_string(), Value::String(mid.clone()));
                }
                p.dao_do_masteries = Some(Value::Object(mast));
            }
            p.tree_points = Some((i64::from(pts) - opened_cost).max(0));
            p.power = Some(built.estimated_power);
            got_power = true;
        }
    }
    let mut needs_natal_refresh = false;
    if realm_idx >= 2
        && let Some(mut p_clone) = db.people.get(pid).cloned()
        && p_clone.natal_item_id.is_none()
    {
        let (start_yr, spy) = start_year_and_spy(gd);
        attune_npc_natal(&mut p_clone, gd, db, &art_pools.eq_cfg, start_yr * spy);
        if p_clone.natal_item_id.is_some()
            && let Some(pm) = db.people.get_mut(pid)
        {
            pm.natal_item_id = p_clone.natal_item_id;
            pm.natal_seasons = p_clone.natal_seasons;
            pm.natal_paused = p_clone.natal_paused;
            pm.natal_anchor_season = p_clone.natal_anchor_season;
            pm.natal_base_seasons = p_clone.natal_base_seasons;
            needs_natal_refresh = true;
        }
    }
    if !got_power || needs_natal_refresh {
        let _ = refresh_power_with_cache(db, pid, graph, gd, cache);
    }
}
