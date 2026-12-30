//! Wave 4A Lane 2 (`T-011`) integration tests:
//! - Formation `lay_mode: "save"` wire fix on `SetDiagramLay` (while preserving `"ambush"` +
//!   `"always"` rejection).
//! - Authoritative compiled-profile `CombatSustainDto` (`qi_regen_per_s`, `qi_burn_per_s`,
//!   `L1..L5` breakdown with caps & L1 soft cap, Wave 28 `100%` crit cap) and dynamic
//!   `combat_talisman_cap` (`fight_stock_cap + World in a Sleeve`) on `CharacterView`.
//! - Sample Spar `Command::RunPracticeFight` with `opponent_tier` (`"typical"` / `"top_end"`)
//!   and `exclude_consumables` (zero WorldDb/RNG/hash mutation, Wave 28 benchmark preserved).

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::json;
use sim_api::{Command, Reply, U64Str, ViewReq, WireError, WireRequest};
use sim_core::{IdKey, ItemId, PersonId, PlaceId};
use sim_data::records_entities::PersonDiagramRecord;
use sim_data::{FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord};
use sim_rules::dao::way::DaoWayCatalog;
use sim_session::SimHost;
use sim_state::{Holder, MoneyCause};

type Res = Result<(), String>;

fn gd() -> Result<Arc<GameData>, String> {
    static CELL: OnceLock<Arc<GameData>> = OnceLock::new();
    if let Some(d) = CELL.get() {
        return Ok(d.clone());
    }
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let loaded =
        Arc::new(GameData::load(&FsAssetSource::new(dir, None)).map_err(|e| e.to_string())?);
    Ok(CELL.get_or_init(|| loaded).clone())
}

fn decode(bytes: &[u8]) -> Reply {
    serde_json::from_slice(bytes).unwrap_or_else(|e| Reply::Error {
        error: WireError {
            code: "decode_err".to_owned(),
            message: e.to_string(),
        },
    })
}

fn cmd(host: &mut SimHost, command: Command) -> Reply {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    decode(&host.post(&serde_json::to_vec(&req).unwrap_or_default()))
}

fn view(host: &mut SimHost, view: ViewReq) -> Reply {
    let req = WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    };
    decode(&host.post(&serde_json::to_vec(&req).unwrap_or_default()))
}

fn pid(n: u32) -> PersonId {
    PersonId::from_raw(n).unwrap_or(PersonId::new(NonZeroU32::MIN))
}
fn iid(n: u32) -> ItemId {
    ItemId::from_raw(n).unwrap_or(ItemId::new(NonZeroU32::MIN))
}
fn lid(n: u32) -> PlaceId {
    PlaceId::from_raw(n).unwrap_or(PlaceId::new(NonZeroU32::MIN))
}

fn combat_host(seed: u64, realm: i64) -> Result<(SimHost, Arc<GameData>), String> {
    let g = gd()?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(g.clone());
    let place: PlaceRecord = serde_json::from_value(json!({
        "id": "l1", "name": "Sparring Courtyard", "kind": "town", "market": true, "density": 3.0,
        "qi": {"shares": {"moc": 35.0, "hoa": 25.0, "kim": 20.0, "thuy": 10.0, "tho": 10.0}}
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid(1), place);

    let hi = sim_rules::cultivation::ladder::band(&g, realm)[1];
    let p1: PersonRecord = serde_json::from_value(json!({
        "id": "p1", "name": "Lin Mo", "alive": true, "is_player": true,
        "age": 38.0, "realm_index": realm, "level": hi, "level_peak": hi, "stage": 2,
        "tu_vi": 100.0, "vitality": 1.0, "location_id": "l1", "home_id": "l1",
        "known_arts": ["a-branch-in-spring", "a-breath-of-road-mist"],
        "known_diagrams": ["truong_xa"],
        "diagram_levels": {"truong_xa": 3},
        "linh_can": {"elements": {"moc": 85.0, "hoa": 70.0, "kim": 60.0}},
        "thien_phu": {"ngo_tinh": 65.0, "can_cot": 65.0, "than_hon": 65.0, "khi_van": 60.0,
                      "dao_tam": 65.0, "mi_luc": 50.0, "nghi_luc": 55.0}
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_person(pid(1), p1);
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        let diag: PersonDiagramRecord = serde_json::from_value(json!({
            "id": "truong_xa",
            "level": 3,
            "lay": true,
            "lay_mode": "auto",
            "slots": [
                {"art_id": "a-branch-in-spring"},
                {"art_id": "a-breath-of-road-mist"}
            ]
        }))
        .map_err(|e| e.to_string())?;
        p.diagram = Some(diag.clone());
        p.diagram_preset_foreseen = Some(diag);
    }
    host.db_mut().ledger.set_player_id_raw(Some(pid(1)));
    host.db_mut().rebuild_indices();
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        25_000.0,
        &MoneyCause::Custom("t011".into()),
    );

    let s = host.session_mut();
    s.player_id = "p1".to_owned();
    s.playthrough_mode = "continue".to_owned();
    s.playthrough_status = "active".to_owned();
    Ok((host, g))
}

#[test]
fn t011_formation_lay_mode_save_succeeds_and_preserves_ambush_guard() -> Res {
    let (mut host, _g) = combat_host(11_011, 2)?;

    let r_foreseen = cmd(
        &mut host,
        Command::SetDiagramLay {
            preset_slot: "foreseen".to_owned(),
            lay_mode: "SAVE".to_owned(),
        },
    );
    assert!(
        matches!(r_foreseen, Reply::ActionAck { .. }),
        "foreseen + lay_mode='SAVE' must succeed case-insensitively, got {r_foreseen:?}"
    );
    let p = host.db().people.get(pid(1)).ok_or("p1 missing")?;
    let diag = p
        .diagram_preset_foreseen
        .as_ref()
        .ok_or("diagram_preset_foreseen missing")?;
    assert!(
        !diag.lay,
        "save mode must set lay = false on foreseen preset"
    );
    assert_eq!(diag.lay_mode.as_deref(), Some("save"));
    // RC-W4R5-09: `"foreseen"` must mirror back to `person.diagram` (matching v1 `game_session.gd:8079`).
    let main_diag = p.diagram.as_ref().ok_or("person.diagram missing")?;
    assert!(
        !main_diag.lay,
        "foreseen save must mirror lay=false to person.diagram"
    );
    assert_eq!(main_diag.lay_mode.as_deref(), Some("save"));

    let r_ambush_save = cmd(
        &mut host,
        Command::SetDiagramLay {
            preset_slot: "ambush".to_owned(),
            lay_mode: "save".to_owned(),
        },
    );
    assert!(
        matches!(r_ambush_save, Reply::ActionAck { .. }),
        "ambush + lay_mode='save' must succeed, got {r_ambush_save:?}"
    );
    let r_ambush_always = cmd(
        &mut host,
        Command::SetDiagramLay {
            preset_slot: "ambush".to_owned(),
            lay_mode: "always".to_owned(),
        },
    );
    assert!(
        matches!(
            r_ambush_always,
            Reply::Error { ref error } if error.code == "ambush_always_carried"
        ),
        "ambush + lay_mode='always' must still be rejected with ambush_always_carried, got {r_ambush_always:?}"
    );
    Ok(())
}

#[test]
fn t011_character_view_emits_compiled_sustain_layers_crit_cap_and_talisman_cap() -> Res {
    let (mut host, g) = combat_host(22_011, 2)?;

    let Reply::CharacterDetail(cv) = view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some("p1".to_owned()),
        },
    ) else {
        return Err("expected CharacterDetail".into());
    };
    let sustain = cv
        .combat_sustain
        .as_deref()
        .ok_or("CharacterView.combat_sustain must be emitted when GameData is loaded")?;
    assert!(
        sustain.qi_regen_per_s > 0.0,
        "compiled qi_regen_per_s must be positive, got {}",
        sustain.qi_regen_per_s
    );
    assert!(
        sustain.qi_burn_per_s > 0.0,
        "compiled qi_burn_per_s with two Qi-cost arts must be positive, got {}",
        sustain.qi_burn_per_s
    );
    assert!(
        (sustain.qi_burn_per_s - 3.6).abs() > 1e-3,
        "qi_burn_per_s ({}) must come from compiled Profile, not legacy 1.8 * slotted_arts stub",
        sustain.qi_burn_per_s
    );
    assert!(
        (sustain.net_qi_per_s - (sustain.qi_regen_per_s - sustain.qi_burn_per_s)).abs() < 0.05,
        "net_qi_per_s must match regen - burn"
    );
    assert!(
        (sustain.crit_cap_pct - 100.0).abs() < 1e-6,
        "Wave 28 crit cap from combat_engine.json must be 100.0%, got {}",
        sustain.crit_cap_pct
    );

    // Verify L1..L5 layer breakdown & caps `[400, 300, 250, 150, 100]` + L1 soft cap `200`.
    assert_eq!(
        sustain.layers.len(),
        5,
        "must emit all 5 damage layers L1..L5"
    );
    let expected_caps = [400.0, 300.0, 250.0, 150.0, 100.0];
    for (i, layer) in sustain.layers.iter().enumerate() {
        assert_eq!(layer.layer, format!("L{}", i + 1));
        assert!(
            (layer.cap - expected_caps[i]).abs() < 1e-6,
            "layer {} cap mismatch: got {}, want {}",
            layer.layer,
            layer.cap,
            expected_caps[i]
        );
        if i == 0 {
            assert_eq!(layer.soft_cap, Some(200.0), "L1 soft_cap must be 200.0");
        } else {
            assert_eq!(layer.soft_cap, None, "L2..L5 must have no soft_cap");
        }
    }

    // Stat rows must reflect the same compiled qi_burn_per_s & qi_regen_per_s.
    let burn_row = cv
        .stats
        .iter()
        .find(|r| r.key == "qi_burn_per_s")
        .ok_or("missing qi_burn_per_s stat row")?;
    assert!(
        (burn_row.total - sustain.qi_burn_per_s).abs() < 1e-6,
        "stat row qi_burn_per_s ({}) must match combat_sustain ({})",
        burn_row.total,
        sustain.qi_burn_per_s
    );

    let base_cap = cv
        .combat_talisman_cap
        .ok_or("missing combat_talisman_cap on CharacterView")?;
    assert!(
        base_cap >= 3,
        "base combat_talisman_cap should be >= 3, got {base_cap}"
    );

    // Unlock the Dao Way node granting `"World in a Sleeve"` and verify +1 cap dynamically!
    let way_cat = DaoWayCatalog::from_game_data(&g).map_err(|e| e.to_string())?;
    let sleeve = way_cat
        .ways
        .values()
        .find_map(|w| {
            w.nodes.iter().find_map(|n| {
                n.effect
                    .as_deref()
                    .filter(|ef| sim_rules::dao::base_effect_name(ef) == "World in a Sleeve")
                    .map(|_| (w.id.clone(), n.local_id))
            })
        })
        .ok_or("World in a Sleeve node not found in DaoWayCatalog")?;
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.ways_unlocked = Some(json!([sleeve.0]));
        p.way_nodes_open = Some(json!({ &sleeve.0: [sleeve.1] }));
    }
    let Reply::CharacterDetail(cv_sleeve) = view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some("p1".to_owned()),
        },
    ) else {
        return Err("expected CharacterDetail (World in a Sleeve)".into());
    };
    assert_eq!(
        cv_sleeve.combat_talisman_cap,
        Some(base_cap + 1),
        "World in a Sleeve must increase dynamic combat_talisman_cap by +1"
    );
    Ok(())
}

#[test]
fn t011_sample_spar_opponent_tier_and_exclude_consumables_zero_mutation() -> Res {
    let (mut host, _g) = combat_host(33_011, 2)?;
    // Add a combat talisman & pill so we can prove zero consumption.
    let tal: ItemRecord = serde_json::from_value(json!({
        "id": "i50", "name": "Fire Bolt Talisman", "kind": "talisman",
        "template_id": "fire_bolt_talisman", "owner_id": "p1", "qty": 3.0, "charges": 3.0, "max_charges": 3.0
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(50), tal);
    host.db_mut().rebuild_indices();

    let hash_before = host.sim_hash();
    let bal_before = host.db().ledger.person_balance(pid(1));

    // Invalid tier must fail with explicit wire error.
    let r_bad = cmd(
        &mut host,
        Command::RunPracticeFight {
            opponent_id: None,
            seed: U64Str::from_u64(33_011),
            opponent_tier: Some("mythic".to_owned()),
            exclude_consumables: Some(true),
        },
    );
    assert!(
        matches!(r_bad, Reply::Error { ref error } if error.code == "invalid_opponent_tier"),
        "expected invalid_opponent_tier error, got {r_bad:?}"
    );

    // Typical vs top_end reference dummy spars.
    let r_typ = cmd(
        &mut host,
        Command::RunPracticeFight {
            opponent_id: None,
            seed: U64Str::from_u64(33_012),
            opponent_tier: Some("typical".to_owned()),
            exclude_consumables: Some(true),
        },
    );
    let Reply::FightPlayback(pb_typ) = r_typ else {
        return Err(format!(
            "expected FightPlayback for typical spar, got {r_typ:?}"
        ));
    };
    assert!(
        pb_typ
            .side_b
            .person_id
            .as_deref()
            .is_some_and(|id| id == "ref_dummy:typical:2"),
        "unexpected typical dummy id: {:?}",
        pb_typ.side_b.person_id
    );
    assert!(!pb_typ.log_rows.is_empty());

    let r_top = cmd(
        &mut host,
        Command::RunPracticeFight {
            opponent_id: None,
            seed: U64Str::from_u64(33_013),
            opponent_tier: Some("top_end".to_owned()),
            exclude_consumables: Some(false),
        },
    );
    let Reply::FightPlayback(pb_top) = r_top else {
        return Err(format!(
            "expected FightPlayback for top_end spar, got {r_top:?}"
        ));
    };
    assert!(
        pb_top
            .side_b
            .person_id
            .as_deref()
            .is_some_and(|id| id == "ref_dummy:top_end:2"),
        "unexpected top_end dummy id: {:?}",
        pb_top.side_b.person_id
    );
    assert!(!pb_top.log_rows.is_empty());
    assert_ne!(
        pb_typ.side_b.person_id, pb_top.side_b.person_id,
        "typical and top_end sample spars must target distinct reference dummies"
    );
    // Stored replay must also be retrievable via ViewReq::FightPlayback.
    let stored_typ = view(
        &mut host,
        ViewReq::FightPlayback {
            fight_id: Some(pb_typ.fight_id.clone()),
        },
    );
    assert!(
        matches!(stored_typ, Reply::FightPlayback(ref pb) if pb.fight_id == pb_typ.fight_id),
        "stored typical sample spar replay must be fetchable by fight_id"
    );

    // Zero mutation of sim_hash, RNG state (via WorldSummary), balance, and talisman qty/charges.
    assert_eq!(
        host.sim_hash(),
        hash_before,
        "Sample Spar must not mutate sim_hash"
    );
    let Reply::WorldSummary(ws_after) = view(&mut host, ViewReq::WorldSummary) else {
        return Err("expected WorldSummary after Sample Spar".into());
    };
    assert_eq!(
        ws_after.sim_hash.to_u64().ok(),
        Some(hash_before),
        "WorldSummary.sim_hash must remain unchanged after Sample Spar"
    );
    assert!(
        (host.db().ledger.person_balance(pid(1)) - bal_before).abs() < 1e-6,
        "Sample Spar must not mutate Linh Thach"
    );
    let tal_after = host.db().items.get(iid(50)).ok_or("talisman vanished")?;
    assert_eq!(tal_after.qty, Some(3.0));
    assert_eq!(tal_after.charges, Some(3.0));

    // RC-W4R5-08: `exclude_consumables: Some(false)` must override stale `extras["fight_prep"]["pure_arena"]`.
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.extras
            .insert("fight_prep".to_owned(), json!({"pure_arena": true}));
    }
    let r_prep = cmd(
        &mut host,
        Command::RunPracticeFight {
            opponent_id: None,
            seed: U64Str::from_u64(33_014),
            opponent_tier: Some("typical".to_owned()),
            exclude_consumables: Some(false),
        },
    );
    assert!(
        matches!(r_prep, Reply::FightPlayback(_)),
        "Sample Spar with exclude_consumables=false over stale pure_arena must succeed: {r_prep:?}"
    );

    // CombatBenchmark remains healthy and consistent.
    let bm_reply = view(
        &mut host,
        ViewReq::CombatBenchmark {
            person_id: Some("p1".to_owned()),
            samples: Some(3),
            tier_mode: None,
        },
    );
    let Reply::CombatBenchmark(bm) = bm_reply else {
        return Err(format!("expected CombatBenchmark, got {bm_reply:?}"));
    };
    assert!(
        bm.ok,
        "CombatBenchmark must remain healthy alongside Sample Spar"
    );
    Ok(())
}

fn set_main_tech_effects(host: &mut SimHost, effects: &[&str]) -> Result<(), String> {
    let tech: sim_data::records_entities::PersonTechRecord = serde_json::from_value(json!({
        "id": "t_sustain",
        "layer": 5,
        "def": {
            "tech_id": "t_sustain",
            "name": "Sustain Test Canon",
            "tier": 3,
            "tech_kind": "main",
            "layers": 5,
            "abilities": [
                {"ability_id": "a-branch-in-spring", "unlock_layer": 1.0},
                {"ability_id": "a-breath-of-road-mist", "unlock_layer": 1.0}
            ],
            "effects": effects
        }
    }))
    .map_err(|e| e.to_string())?;
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.main_tech = Some("t_sustain".to_owned());
        p.techniques.insert("t_sustain".to_owned(), tech);
    }
    Ok(())
}

/// 1:1 regression for `T-011-P1-01` (`RC-W4R5-04`): `CombatSustainDto` must evaluate
/// opening-known conditional & scaled `on: "always"` effects while keeping `cycle.*` / `foe.*`
/// strictly unknown (`game_query.gd:10186-10261`).
#[test]
fn t011_sustain_evaluates_opening_conditional_and_scaled_always_effects() -> Res {
    let (mut host, g) = combat_host(44_011, 2)?;
    let get_sustain = |host: &mut SimHost| -> Result<sim_api::CombatSustainDto, String> {
        let Reply::CharacterDetail(cv) = view(
            host,
            ViewReq::CharacterDetail {
                person_id: Some("p1".to_owned()),
            },
        ) else {
            return Err("expected CharacterDetail".into());
        };
        cv.combat_sustain
            .map(|b| *b)
            .ok_or_else(|| "missing combat_sustain".to_owned())
    };

    // Baseline with formation laid (`field_up == 1`).
    let base = get_sustain(&mut host)?;

    // 1. `Earth Vein Tap`: `own.field_up == 0 -> no_regen: 1`, `own.field_up == 1 -> +regen`.
    set_main_tech_effects(&mut host, &["Earth Vein Tap"])?;
    let _ = cmd(
        &mut host,
        Command::SetDiagramLay {
            preset_slot: "foreseen".to_owned(),
            lay_mode: "save".to_owned(),
        },
    );
    let no_field = get_sustain(&mut host)?;
    assert!(
        no_field.passive_qi_regen_per_s.abs() < 1e-6,
        "Earth Vein Tap with unlaid formation (field_up==0) must zero passive_qi_regen_per_s, got {}",
        no_field.passive_qi_regen_per_s
    );
    let _ = cmd(
        &mut host,
        Command::SetDiagramLay {
            preset_slot: "foreseen".to_owned(),
            lay_mode: "always".to_owned(),
        },
    );
    let with_field = get_sustain(&mut host)?;
    assert!(
        with_field.passive_qi_regen_per_s > base.passive_qi_regen_per_s,
        "Earth Vein Tap with laid formation (field_up==1) must raise passive_qi_regen_per_s ({} vs base {})",
        with_field.passive_qi_regen_per_s,
        base.passive_qi_regen_per_s
    );

    // 2. `Everything Carried Is Self-Made` scaled by `own.weapon_count == 2` (+12 L3, +8% pierce).
    set_main_tech_effects(&mut host, &[])?;
    let weapon_base = g
        .combat_bases
        .iter()
        .find(|(_, _, b)| b.roles.iter().any(|r| r == "weapon"))
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no weapon combat_base in GameData")?;
    for (idx, slot) in [(61_u32, "weapon"), (62_u32, "extra_0")] {
        let it: ItemRecord = serde_json::from_value(json!({
            "id": format!("i{idx}"), "name": format!("Test Blade {idx}"), "kind": "artifact",
            "base": weapon_base, "slot": slot, "owner_id": "p1", "grade": 2, "equipped": true
        }))
        .map_err(|e| e.to_string())?;
        host.db_mut().upsert_item(iid(idx), it);
    }
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        if let Some(ref mut tp) = p.thien_phu {
            tp.than_hon = 95.0;
        }
        p.equipped = Some(json!({
            "weapon": "i61",
            "extra_0": "i62"
        }));
        let mut eq = sim_core::OrdMap::new();
        eq.insert("weapon".to_owned(), "i61".to_owned());
        eq.insert("extra_0".to_owned(), "i62".to_owned());
        p.equip_slots = Some(eq);
    }
    host.db_mut().rebuild_indices();
    let base_2w = get_sustain(&mut host)?;
    set_main_tech_effects(&mut host, &["Everything Carried Is Self-Made"])?;
    let scaled_2w = get_sustain(&mut host)?;
    assert!(
        scaled_2w.layers[2].value >= base_2w.layers[2].value + 12.0 - 0.15,
        "Everything Carried Is Self-Made (2 weapons) must add +12 L3 ({} vs base {})",
        scaled_2w.layers[2].value,
        base_2w.layers[2].value
    );
    assert!(
        scaled_2w.pierce_pct >= base_2w.pierce_pct + 8.0 - 0.15,
        "Everything Carried Is Self-Made (2 weapons) must add +8% pierce ({} vs base {})",
        scaled_2w.pierce_pct,
        base_2w.pierce_pct
    );

    // 3. `Crane Stance`: `own.hp_share >= 0.8 -> +3% evade`.
    set_main_tech_effects(&mut host, &["Crane Stance"])?;
    let crane = get_sustain(&mut host)?;
    assert!(
        crane.evade_pct >= base_2w.evade_pct + 3.0 - 0.15,
        "Crane Stance (hp_share==1.0) must add +3% evade ({} vs base {})",
        crane.evade_pct,
        base_2w.evade_pct
    );

    // 4. Negative control: `Day and Night` (`cycle.20 < 10 -> +25 L5`) MUST NOT fire!
    set_main_tech_effects(&mut host, &["Day and Night"])?;
    let cycle_eff = get_sustain(&mut host)?;
    assert!(
        (cycle_eff.layers[4].value - base_2w.layers[4].value).abs() < 1e-6,
        "cycle.* effect Day and Night must remain unknown in opening telemetry ({} vs base {})",
        cycle_eff.layers[4].value,
        base_2w.layers[4].value
    );

    // 5. `NoConditionalL5` parity (`RC-R5-RECHECK-P2-01`): `Steady Power` must suppress
    // scaled `L5` effects (`Years Are Power`, `has_scale == true`, `conds.is_empty()`).
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.age = 200.0;
    }
    set_main_tech_effects(&mut host, &["Years Are Power"])?;
    let scaled_l5 = get_sustain(&mut host)?;
    assert!(
        scaled_l5.layers[4].value > base_2w.layers[4].value + 1.0,
        "Years Are Power must add scaled L5 at age 200 ({} vs base {})",
        scaled_l5.layers[4].value,
        base_2w.layers[4].value
    );
    set_main_tech_effects(&mut host, &["Steady Power"])?;
    let steady_only = get_sustain(&mut host)?;
    set_main_tech_effects(&mut host, &["Steady Power", "Years Are Power"])?;
    let steady_plus_scaled = get_sustain(&mut host)?;
    assert!(
        (steady_plus_scaled.layers[4].value - steady_only.layers[4].value).abs() < 1e-6,
        "Steady Power (NoConditionalL5) must suppress scaled L5 from Years Are Power ({} vs {})",
        steady_plus_scaled.layers[4].value,
        steady_only.layers[4].value
    );
    Ok(())
}

/// 1:1 regression for `T-011-P1-02` (`RC-W4R5-04`): `ModKeyId::CritCapTo` must fold via
/// `Option::min` (honoring `0.0` keystones and taking minimum across multiple caps) while
/// respecting record-level `e.filter` so basic-only `Six-Line Auspicious Omen` stays excluded.
#[test]
fn t011_sustain_crit_cap_to_zero_and_min_aggregation_respects_basic_filter() -> Res {
    let (mut host, _g) = combat_host(55_011, 2)?;
    let crit_cap = |host: &mut SimHost| -> Result<f64, String> {
        let Reply::CharacterDetail(cv) = view(
            host,
            ViewReq::CharacterDetail {
                person_id: Some("p1".to_owned()),
            },
        ) else {
            return Err("expected CharacterDetail".into());
        };
        cv.combat_sustain
            .map(|s| s.crit_cap_pct)
            .ok_or_else(|| "missing combat_sustain".to_owned())
    };

    // 1. Global zero-crit keystone (`Water Pierces Stone`: `crit_cap_to = 0`).
    set_main_tech_effects(&mut host, &["Water Pierces Stone"])?;
    let cap_zero = crit_cap(&mut host)?;
    assert!(
        cap_zero.abs() < 1e-6,
        "Water Pierces Stone must lower crit_cap_pct to 0.0%, got {cap_zero}"
    );

    // 2. Multi-keystone minimum (`Called Blow` 0.35 + `One Bowl Clears the Heart` 0.25 -> 25.0%).
    set_main_tech_effects(&mut host, &["Called Blow", "One Bowl Clears the Heart"])?;
    let cap_min = crit_cap(&mut host)?;
    assert!(
        (cap_min - 25.0).abs() < 1e-6,
        "Called Blow (35%) + One Bowl Clears the Heart (25%) must take min = 25.0%, got {cap_min}"
    );

    // 3. Basic-only filter negative control (`Six-Line Auspicious Omen` has `filter: {kind: basic}`).
    set_main_tech_effects(&mut host, &["Six-Line Auspicious Omen"])?;
    let cap_basic_only = crit_cap(&mut host)?;
    assert!(
        (cap_basic_only - 100.0).abs() < 1e-6,
        "Six-Line Auspicious Omen (kind:basic) must not cap global crit_cap_pct, got {cap_basic_only}"
    );
    Ok(())
}
