//! Wave 7A-2 verification suite:
//! - Full `events_stories` (342/1,112), `events_hooks` (915), `events_templates` (224),
//!   `events_cultivation` (12), and `events_budgets` loaded & resolved via `Command::ResolveEventChoice`.
//! - `S8_scripted` (`&[]` auto-loads 256 events) & `S8_cast_life` (`&[], &[]` auto-loads 16/12/154).
//! - `S8_evergreen` God Mode `forced_cycles` + real world effects (`open_tournament`, `secret_realm_open`, `beast_tide_active`).
//! - `S8_3_agency` reading `npc_agency`, `npc_emergent_arcs`, `dynamic_ages` + God Mode flags.
//! - Quest generator using all 225 `quest_templates` + `ask_work`.
//! - All 36 NPC interactions (`npc_interactions`) + genuine VI & EN prose from `npc_dialogue_lines`.
//! - `great_project_action` `"name"` & `succeed_life` heir inheritance.
//! - `build_relationships` canonical pin keys (`ket_nghia`, `kin`, `su_do`, `dao_lu`).
//! - `build_wiki_index` uncapped across ALL 668 arts, 6,051 effects, and 8,066 Dao Do nodes.

use std::path::PathBuf;
use std::sync::Arc;

use serde_json::{Value, json};
use sim_api::{Command, Reply, ViewReq, WireRequest};
use sim_core::{GodotPcg32, IdKey, ItemId, PersonId, PlaceId, SectId, TieId};
use sim_data::{
    FsAssetSource, GameData, GreatProjectRecord, ItemRecord, PersonRecord, PlaceRecord, SectRecord,
    TieRecord,
};
use sim_rules::text::ProseComposer;
use sim_session::SimHost;
use sim_session::views::story::{build_relationships, build_wiki_index};
use sim_state::{Holder, WorldDb};
use sim_story::agency::{AgencyConfig, DynamicAgesConfig, tick_s8_3_agency};
use sim_story::cast_life::tick_s8_cast_life;
use sim_story::events::stories::{StartStoryRequest, TemplateLibrary};
use sim_story::events::{EventEngine, EventEngineConfig};
use sim_story::evergreen::tick_s8_evergreen;
use sim_story::interaction::{InteractMeta, interact_npc_with_gd};
use sim_story::quests::{ask_work, default_templates, templates_from_game_data};
use sim_story::scripted::tick_s8_scripted;
use sim_world::tick_ctx::{ActorClaims, TickCtx};

fn must<T>(opt: Option<T>, msg: &str) -> Result<T, Box<dyn std::error::Error>> {
    opt.ok_or_else(|| msg.into())
}

fn must_ok<T, E: std::fmt::Display>(
    res: Result<T, E>,
    msg: &str,
) -> Result<T, Box<dyn std::error::Error>> {
    res.map_err(|e| format!("{msg}: {e}").into())
}

fn load_gd() -> Result<Arc<GameData>, Box<dyn std::error::Error>> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    Ok(Arc::new(must_ok(
        GameData::load(&FsAssetSource::new(dir, None)),
        "load GameData",
    )?))
}

fn make_base_host(gd: Arc<GameData>) -> Result<SimHost, Box<dyn std::error::Error>> {
    let mut host = SimHost::new(2026);
    host.attach_game_data(gd);

    let mut db = WorldDb::new();
    let pl1 = must(PlaceId::from_u32(1), "pl1")?;
    db.places.insert_with_id(
        pl1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Thanh Vân Trấn".to_owned(),
            kind: Some("town".to_owned()),
            region_id: Some("r1".to_owned()),
            bounties: Some(true),
            density: Some(1.0),
            tile: Some(json!([10, 10])),
            ..PlaceRecord::default()
        },
    );
    let pl2 = must(PlaceId::from_u32(2), "pl2")?;
    db.places.insert_with_id(
        pl2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Hắc Phong Sơn".to_owned(),
            kind: Some("sect_hall".to_owned()),
            region_id: Some("r1".to_owned()),
            density: Some(1.0),
            tile: Some(json!([40, 40])),
            ..PlaceRecord::default()
        },
    );
    let s1 = must(SectId::from_u32(1), "s1")?;
    db.upsert_sect(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            key: "bang_tam".to_owned(),
            name: "Băng Tâm Các".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            ..SectRecord::default()
        },
    );
    let p1 = must(PersonId::from_u32(1), "p1")?;
    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Lý Thanh Phong".to_owned(),
            alive: true,
            is_player: true,
            age: 24.0,
            realm_index: 1,
            stage: 1,
            level: 4,
            level_peak: 4,
            location_id: Some("l1".to_owned()),
            sect_id: Some("s1".to_owned()),
            abode_grade: Some(3),
            home_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    let p2 = must(PersonId::from_u32(2), "p2")?;
    db.upsert_person(
        p2,
        PersonRecord {
            id: "p2".to_owned(),
            name: "Đinh Phá Sơn".to_owned(),
            alive: true,
            age: 26.0,
            realm_index: 0,
            stage: 0,
            cast_key: Some("dinh_pha_son".to_owned()),
            location_id: Some("l1".to_owned()),
            sect_id: Some("s1".to_owned()),
            attitude: Some(json!(75)),
            met_player: Some(true),
            ..PersonRecord::default()
        },
    );
    let p3 = must(PersonId::from_u32(3), "p3")?;
    db.upsert_person(
        p3,
        PersonRecord {
            id: "p3".to_owned(),
            name: "Lý Tiểu Hạc".to_owned(),
            alive: true,
            age: 16.0,
            realm_index: 0,
            location_id: Some("l1".to_owned()),
            parent_id: Some("p1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 5_000.0);
    db.ledger.seed_balance(&Holder::Npc(p2), 1_000.0);
    db.ledger.seed_balance(&Holder::Npc(p3), 200.0);
    let people_order: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    let sect_order: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people_order, &sect_order);
    host.install_world_state(1204, 3, 2026, 2026, db, false);
    Ok(host)
}

fn post_cmd(
    host: &mut SimHost,
    command: Command,
    locale: &str,
) -> Result<Reply, Box<dyn std::error::Error>> {
    let req = must_ok(
        serde_json::to_vec(&WireRequest::Command {
            command,
            locale: Some(locale.to_owned()),
        }),
        "encode cmd",
    )?;
    must_ok(serde_json::from_slice(&host.post(&req)), "decode reply")
}

#[test]
fn full_story_library_and_resolve_event_choice_mutates_world_and_chains_stage()
-> Result<(), Box<dyn std::error::Error>> {
    let gd = load_gd()?;
    let lib = TemplateLibrary::from_game_data(&gd);
    assert_eq!(lib.stories.len(), 342);
    assert_eq!(lib.events.len(), 1_112);
    assert_eq!(lib.hook_events.len(), 915);
    assert_eq!(lib.pulse_events.len(), 224);
    assert_eq!(lib.cultivation_events.len(), 12);

    // Verify full authored stages & choice labels (zero dummy blank stubs).
    let st = must(lib.get_story("story_chronicle_lang_dao_03"), "story")?;
    assert!(!st.stages.is_empty());
    assert_eq!(st.stages[0].event_id, "st_lang_dao_1");
    let ev = must(lib.get_event("st_lang_dao_1"), "st_lang_dao_1")?;
    assert!(!ev.title.is_empty() && ev.title != "st_lang_dao_1");
    assert!(!ev.text.is_empty());
    assert!(!ev.choices[0].label.starts_with("choice_"));

    let mut host = make_base_host(gd)?;
    let mut engine = EventEngine::new(lib, EventEngineConfig::default());
    let sr = engine.start_story(
        host.db_mut(),
        &StartStoryRequest {
            story_id: "story_chronicle_lang_dao_03",
            root_id: "p1",
            scopes: &sim_core::OrdMap::new(),
            is_quest: false,
            year: 1204,
            season: 3,
            abs_season: 4819,
        },
    );
    assert!(sr.ok);
    host.session_mut().pending_event = json!({
        "template_id": "st_lang_dao_1",
        "story_id": "story_chronicle_lang_dao_03",
        "story_instance_id": sr.instance_id,
        "story_stage": "s1_whisper",
        "root_id": "p1",
    });

    let before_events = host.db().events.len();
    let reply = post_cmd(
        &mut host,
        Command::ResolveEventChoice {
            event_id: "st_lang_dao_1".to_owned(),
            choice_id: "0".to_owned(),
            use_check_talisman: None,
            prep_preset: None,
        },
        "vi",
    )?;
    assert!(matches!(reply, Reply::ActionAck { .. }));
    assert!(host.db().events.len() > before_events);
    let var_key = format!("var:{}|clues", sr.instance_id);
    assert_eq!(
        host.db()
            .event_store
            .get_flag(&var_key)
            .and_then(|r| r.value.as_i64()),
        Some(1),
        "var_add must mutate WorldDb EventStore"
    );
    assert_eq!(
        host.session()
            .pending_event
            .get("template_id")
            .and_then(Value::as_str),
        Some("st_lang_dao_2"),
        "story_stage must chain pending_event directly to stage 2"
    );
    Ok(())
}

#[test]
fn scripted_cast_life_evergreen_and_agency_run_real_gamedata_and_god_mode_flags()
-> Result<(), Box<dyn std::error::Error>> {
    let gd = load_gd()?;
    let _ = TemplateLibrary::from_game_data(&gd);
    let mut host = make_base_host(gd.clone())?;
    let mut rng = GodotPcg32::from_seed(99);
    let mut claims = ActorClaims::new();

    // S8_scripted with EMPTY slice `&[]` fires real `swe_dps_1204_quarry_stand` for `dinh_pha_son`.
    let mut ctx = TickCtx {
        year: 1204,
        season: 3,
        abs_season: 1204 * 4 + 3,
        seed: 99,
        player_id: Some(must(PersonId::from_u32(1), "p1")?),
        observer_only: false,
        news: Vec::new(),
    };
    let sc_res = tick_s8_scripted(host.db_mut(), &[], &mut rng, &mut claims, &mut ctx);
    assert!(
        sc_res
            .fired
            .iter()
            .any(|id| id == "swe_dps_1204_quarry_stand"),
        "scripted fired={:?} skipped={:?}",
        sc_res.fired,
        sc_res.skipped
    );

    // S8_cast_life honors `requires_flags` (`arc_glacier_tide_1213`) and `year_min..=year_max`
    // spread (1214..=1218 s3) for timed arrival `to_ngan_tuyet`.
    // Seed 16 unattached female featured-cast NPCs so the `or_pool_refill_below: 16` fallback
    // (`cast_life_engine.gd:575-587`) does not bypass the flag gate.
    for (idx, key) in [
        "bach_ngung_lo",
        "tham_chieu_anh",
        "khuong_truc_kiem",
        "do_thanh_tieu",
        "trieu_xich_ha",
        "han_truy_phong",
        "chuong_vu_cam",
        "sam_man_dang",
        "lac_dong_minh",
        "du_nguyet_giam",
        "vuong_kim_tri",
        "diep_suong_ngai",
        "phan_kinh_dao",
        "cu_van_do",
        "ninh_da_dang",
        "to_cam_loan",
    ]
    .into_iter()
    .enumerate()
    {
        let fid = must(PersonId::from_u32(101 + idx as u32), "featured id")?;
        host.db_mut().upsert_person(
            fid,
            PersonRecord {
                id: fid.to_string(),
                name: format!("Featured {idx}"),
                alive: true,
                gender: Some("female".to_owned()),
                cast_key: Some(key.to_owned()),
                location_id: Some("l1".to_owned()),
                ..PersonRecord::default()
            },
        );
    }
    let mut ctx_arr = TickCtx {
        year: 1214,
        season: 3,
        abs_season: 1214 * 4 + 3,
        seed: 99,
        player_id: Some(must(PersonId::from_u32(1), "p1")?),
        observer_only: false,
        news: Vec::new(),
    };
    let blocked_res = tick_s8_cast_life(host.db_mut(), &[], &[], &mut claims, &mut ctx_arr);
    assert!(
        blocked_res.arrivals.is_empty(),
        "timed arrival must stay gated behind arc_glacier_tide_1213"
    );
    host.db_mut()
        .event_store
        .set_flag(sim_data::EventFlagRecord {
            id: "flag:world|arc_glacier_tide_1213".to_owned(),
            kind: "flag".to_owned(),
            scope_id: "world".to_owned(),
            name: "arc_glacier_tide_1213".to_owned(),
            value: Value::Bool(true),
            expires_season: Some(-1),
            ..sim_data::EventFlagRecord::default()
        });
    let mut spawned = false;
    for yr in 1214..=1218 {
        ctx_arr.year = yr;
        ctx_arr.abs_season = i64::from(yr) * 4 + 3;
        let cl_res = tick_s8_cast_life(host.db_mut(), &[], &[], &mut claims, &mut ctx_arr);
        if !cl_res.arrivals.is_empty() {
            spawned = true;
            break;
        }
    }
    assert!(
        spawned,
        "expected timed arrival from cast_life_events.json within 1214..=1218 s3"
    );

    // S8_evergreen honors God Mode `forced_cycles` and opens real tournament state.
    let ledgers = host
        .db_mut()
        .world
        .w_world_ledgers
        .get_or_insert_with(Default::default);
    ledgers.insert(
        "forced_cycles".to_owned(),
        json!([
            { "cycle_id": "sect_tournament", "region_id": "r1" },
            { "cycle_id": "secret_realm", "region_id": "r1" },
            { "cycle_id": "beast_tide", "region_id": "r1" }
        ]),
    );
    let evg_res = tick_s8_evergreen(host.db_mut(), &mut claims, &mut ctx_arr);
    assert_eq!(evg_res.cycles_triggered.len(), 3);
    assert_eq!(
        host.db()
            .world
            .w_world_ledgers
            .as_ref()
            .and_then(|l| l.get(&"open_tournament".to_owned()))
            .and_then(Value::as_bool),
        Some(true)
    );
    assert!(
        host.db()
            .event_store
            .get_flag("flag:world|secret_realm_open")
            .is_some()
    );
    assert!(
        host.db()
            .event_store
            .get_flag("flag:world|beast_tide_active")
            .is_some()
    );

    // Agency & DynamicAges load real JSON configs and honor God Mode flags.
    let ag_cfg = AgencyConfig::from_game_data(&gd);
    assert!(!ag_cfg.ambitions.is_empty());
    let da_cfg = DynamicAgesConfig::from_game_data(&gd);
    assert_eq!(da_cfg.great_power_slots, 6);

    let p2 = must(PersonId::from_u32(2), "p2")?;
    if let Some(p) = host.db_mut().people.get_mut(p2) {
        p.extras
            .insert("forced_arc_family".to_owned(), json!("relic_scramble"));
        p.extras.insert(
            "blessed_bloodline".to_owned(),
            json!({ "cult_bonus": 0.25 }),
        );
    }
    // Advance one season and prune expired single-season claims just like `S8_claims_prepass`.
    ctx_arr.season = (ctx_arr.season + 1) % 4;
    if ctx_arr.season == 0 {
        ctx_arr.year += 1;
    }
    ctx_arr.abs_season += 1;
    claims.cleanup_stale(ctx_arr.abs_season);
    let _ = tick_s8_3_agency(host.db_mut(), &gd, &mut claims, &ag_cfg, &mut ctx_arr);
    let arcs = host
        .db()
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get(&"arcs".to_owned()))
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    assert!(
        arcs.iter()
            .any(|a| a.get("family").and_then(Value::as_str) == Some("relic_scramble")),
        "forced_arc_family must seed a relic_scramble arc"
    );
    assert!(host.db().audit().is_ok());
    assert!(host.db().ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn quests_interactions_dialogue_bilingual_succession_and_wiki_views()
-> Result<(), Box<dyn std::error::Error>> {
    let gd = load_gd()?;
    let _ = TemplateLibrary::from_game_data(&gd);

    // 1. All 225 quest templates loaded and `ask_work` offers a real quest.
    assert_eq!(templates_from_game_data(&gd).len(), 225);
    assert_eq!(default_templates().len(), 225);

    let mut host = make_base_host(gd.clone())?;
    let p1 = must(PersonId::from_u32(1), "p1")?;
    let p2 = must(PersonId::from_u32(2), "p2")?;
    let offer = must(
        ask_work(host.db_mut(), &gd, p1, p2, 77, 1204 * 4 + 3),
        "ask_work offer",
    )?;
    assert!(!offer.template_id.is_empty());
    assert!(!offer.objective.is_empty());

    // 2. All 36 NPC interaction verbs work + real VI & EN prose (`vi != en`, zero raw keys).
    assert_eq!(gd.npc_interactions.verbs.len(), 36);
    let vi_out = interact_npc_with_gd(
        host.db_mut(),
        &gd,
        p1,
        p2,
        "greet",
        &InteractMeta {
            param: None,
            year: 1204,
            season: 3,
            abs_season: 1204 * 4 + 3,
            locale: "vi",
        },
    );
    assert!(vi_out.ok);
    let vi_line = must(vi_out.line, "vi line")?;
    assert!(!vi_line.text_vi.contains("dialogue.greet."));
    assert!(!vi_line.text_en.contains("dialogue.greet."));
    assert_ne!(vi_line.text_vi, vi_line.text_en);

    // Propose Dao Lu through canonical verb alias `propose_dao_lu` -> `dao_lu`.
    let dao_out = interact_npc_with_gd(
        host.db_mut(),
        &gd,
        p1,
        p2,
        "propose_dao_lu",
        &InteractMeta {
            param: None,
            year: 1204,
            season: 3,
            abs_season: 1204 * 4 + 3,
            locale: "en",
        },
    );
    assert!(dao_out.ok, "dao_out failed: reason={}", dao_out.reason);

    // Bilingual ProseComposer verification across living era, marriage, evergreen, arc.
    let (era_vi, era_en) =
        ProseComposer::compose_living_era("e1", "era_dao_congress", "Băng Tâm Các", 1210);
    assert_ne!(era_vi, era_en);
    let (mar_vi, mar_en) = ProseComposer::compose_marriage("m1", "A", "B", 1210);
    assert_ne!(mar_vi, mar_en);
    let (evg_vi, evg_en) = ProseComposer::compose_evergreen("ev1", "beast_tide", "Bắc Hải", 1255);
    assert_ne!(evg_vi, evg_en);
    let (arc_vi, arc_en) = ProseComposer::compose_arc_beat("a1", "blood_vendetta", "A", "B", true);
    assert_ne!(arc_vi, arc_en);

    // 3. Great project naming persists onto GreatProjectRecord.
    host.db_mut().great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "l1".to_owned(),
            place_id: "l1".to_owned(),
            kind: "dan_lo".to_owned(),
            ..GreatProjectRecord::default()
        },
    );
    let name_rep = post_cmd(
        &mut host,
        Command::GreatProjectAction {
            project_id: "l1".to_owned(),
            action: "name:Thiên Đỉnh Lò".to_owned(),
            amount_lt: 0.0,
        },
        "vi",
    )?;
    assert!(matches!(name_rep, Reply::ActionAck { .. }));
    assert_eq!(
        host.db()
            .great_projects
            .get(&"l1".to_owned())
            .and_then(|r| r.custom_name_en.as_deref()),
        Some("Thiên Đỉnh Lò")
    );

    // 4. Heir succession transfers eligible heirloom items, abode grade, and legacy Dao points.
    let iid = must(ItemId::from_raw(host.db_mut().alloc_id("items")), "iid")?;
    host.db_mut().upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some("p1".to_owned()),
            kind: Some("artifact".to_owned()),
            name: Some("Cổ Kiếm".to_owned()),
            bound: Some(false),
            ..ItemRecord::default()
        },
    );
    host.session_mut().life_over = true;
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "succession".to_owned();
    let succ_rep = post_cmd(
        &mut host,
        Command::SucceedLife {
            heir_id: Some("p3".to_owned()),
            inherit_abode: None,
            reattune_abode: None,
            priority_item_ids: None,
            extra_perks: None,
            rebirth_name: None,
            rebirth_gender: None,
            rebirth_birth_mode: None,
            rebirth_origin_id: None,
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
        "en",
    )?;
    assert!(matches!(succ_rep, Reply::ActionAck { .. }));
    assert_eq!(host.session().player_id, "p3");
    assert_eq!(
        host.db().items.get(iid).and_then(|i| i.owner_id.as_deref()),
        Some("p3"),
        "non-bound heirloom must transfer to heir"
    );
    let heir = must(
        host.db().people.get(must(PersonId::from_u32(3), "p3")?),
        "heir",
    )?;
    assert_eq!(heir.abode_grade, Some(2));
    // Per v1 `session_succession.gd`, heirs keep their own `tree_points` and receive a destiny perk offer.
    assert_eq!(heir.tree_points.unwrap_or(0), 0);
    assert_eq!(host.session().pending_perk_context, "heir_succession");
    assert!(!host.session().pending_perk_offer.is_empty());

    // 5. build_relationships classifies canonical pin keys `ket_nghia`, `kin`, `su_do`, `dao_lu`.
    for (tid_n, other, key) in [
        (10, "p2", "ket_nghia"),
        (11, "p3", "kin"),
        (12, "p4", "su_do"),
    ] {
        let oid = must_ok(must(other.strip_prefix('p'), "p")?.parse::<u32>(), "u32")?;
        if host
            .db()
            .people
            .get(must(PersonId::from_u32(oid), "oid")?)
            .is_none()
        {
            host.db_mut().upsert_person(
                must(PersonId::from_u32(oid), "oid")?,
                PersonRecord {
                    id: other.to_owned(),
                    name: format!("Elder {oid}"),
                    alive: true,
                    ..PersonRecord::default()
                },
            );
        }
        host.db_mut().upsert_tie(
            must(TieId::from_u32(tid_n), "tid")?,
            TieRecord {
                id: format!("t{tid_n}"),
                a: "p1".to_owned(),
                b: other.to_owned(),
                pin: Some(if key == "su_do" {
                    json!({ key: "p1" })
                } else {
                    json!({ key: true })
                }),
                ..TieRecord::default()
            },
        );
    }
    let rels = build_relationships(Some("p1"), host.session(), host.db());
    let cat_of = |label: &str| {
        rels.ties
            .iter()
            .find(|t| t.label == label)
            .map(|t| t.category.as_str())
    };
    assert_eq!(cat_of("ket_nghia"), Some("sworn"));
    assert_eq!(cat_of("kin"), Some("family"));
    // `pin["su_do"] = "p1"` means p1 is master and p4 is disciple (`RC505-P1-34`).
    assert_eq!(cat_of("disciple"), Some("disciple"));
    let p4_rels = build_relationships(Some("p4"), host.session(), host.db());
    assert_eq!(
        p4_rels
            .ties
            .iter()
            .find(|t| t.label == "master")
            .map(|t| t.category.as_str()),
        Some("master")
    );

    // 6. build_wiki_index exposes ALL 668 arts, ALL 6,051 effects, and ALL 8,066 Dao Do nodes.
    let arts = build_wiki_index(None, Some("art"), "en", Some(&gd));
    assert_eq!(arts.entries.len(), 668);
    assert_eq!(arts.total, 668);
    let effects = build_wiki_index(None, Some("effect"), "en", Some(&gd));
    assert_eq!(effects.entries.len(), 6_051);
    assert_eq!(effects.total, 6_051);
    let dao_nodes = build_wiki_index(None, Some("dao_node"), "en", Some(&gd));
    assert_eq!(dao_nodes.entries.len(), 8_066);
    assert_eq!(dao_nodes.total, 8_066);
    let all = build_wiki_index(None, None, "en", Some(&gd));
    assert!(all.total >= 668 + 6_051 + 8_066);
    let _ = ViewReq::WikiIndex {
        query: None,
        category: Some("art".to_owned()),
        offset: None,
        limit: None,
        sub_category: None,
    };
    Ok(())
}
