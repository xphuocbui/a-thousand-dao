//! Wave 5A Lane 1 integration tests for `T-012` (preflight extraction & diagnostics),
//! `T-015` (per-side missed-cast / fatigue attribution & unambiguous body-shield / ward soak),
//! and `T-039` (`CombatBenchmark` additive `tier_mode`: `"peer" | "plus_one" | "ladder"`).

use std::collections::BTreeMap;
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{
    BuildPreflightDto, CombatBenchmarkView, FighterLookDto, Reply, ViewReq, WireError, WireRequest,
};
use sim_core::{IdKey, ItemId, PersonId, PlaceId};
use sim_data::records_entities::{
    ItemAbilityEntry, PersonDiagramRecord, PersonTechDefRecord, PersonTechRecord,
};
use sim_data::{FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord};
use sim_session::SimHost;
use sim_session::views::character::build_character_detail;
use sim_session::views::fight::run_live_practice_fight;
use sim_state::{SessionState, WorldDb};
use sim_world::build_gen::preflight::analyze_person;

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

fn pid(n: u32) -> PersonId {
    PersonId::from_raw(n).unwrap_or(PersonId::new(NonZeroU32::MIN))
}
fn iid(n: u32) -> ItemId {
    ItemId::from_raw(n).unwrap_or(ItemId::new(NonZeroU32::MIN))
}
fn lid(n: u32) -> PlaceId {
    PlaceId::from_raw(n).unwrap_or(PlaceId::new(NonZeroU32::MIN))
}

fn decode(bytes: &[u8]) -> Reply {
    serde_json::from_slice(bytes).unwrap_or_else(|e| Reply::Error {
        error: WireError {
            code: "decode_err".to_owned(),
            message: e.to_string(),
        },
    })
}

fn query_view(host: &mut SimHost, view: ViewReq) -> Reply {
    let req = WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    };
    decode(&host.post(&serde_json::to_vec(&req).unwrap_or_default()))
}

fn make_base_person(id_num: u32, name: &str, realm: i64) -> Result<PersonRecord, String> {
    serde_json::from_value(json!({
        "id": format!("p{id_num}"),
        "name": name,
        "alive": true,
        "is_player": id_num == 1,
        "age": 32.0,
        "realm_index": realm,
        "stage": 1,
        "level": 10,
        "level_peak": 10,
        "vitality": 1.0,
        "linh_can": {"elements": {"kim": 80.0, "moc": 75.0, "hoa": 75.0, "thuy": 70.0, "tho": 70.0}},
        "thien_phu": {
            "ngo_tinh": 65.0, "can_cot": 65.0, "than_hon": 65.0,
            "khi_van": 60.0, "dao_tam": 60.0, "mi_luc": 50.0, "nghi_luc": 55.0
        }
    }))
    .map_err(|e| e.to_string())
}

const RAW_VI_ELEMENT_SLUGS: &[&str] = &[
    "kim", "moc", "thuy", "hoa", "tho", "loi", "bang", "am", "quang", "phong", "huyet", "hu_khong",
    "hon_don",
];

#[test]
fn t012_preflight_ingests_way_mastery_side_tree_and_unhydrated_manuals() -> Res {
    let g = gd()?;
    let mut db = WorldDb::default();
    let mut p = make_base_person(1, "Preflight Scholar", 2)?;

    // 1. Find a real unhydrated Cong Phap template with at least one ability at layer <= 6.
    let (unhyd_key, expected_art_id) = g
        .items_cong_phap
        .templates
        .iter()
        .find_map(|(_, k, tpl)| {
            let aid = tpl.abilities.iter().find_map(|ab| {
                let id = ab.get("ability_id").and_then(sim_data::DataVal::as_str)?;
                let ul = ab
                    .get("unlock_layer")
                    .and_then(sim_data::DataVal::as_f64)
                    .unwrap_or(1.0);
                (ul <= 6.0 && !id.is_empty() && g.combat_arts.get_by_key(id).is_some())
                    .then(|| id.to_owned())
            })?;
            Some((k.to_owned(), aid))
        })
        .ok_or("no suitable CongPhap template with ability found")?;
    p.techniques.insert(
        unhyd_key.clone(),
        PersonTechRecord {
            id: Some(unhyd_key.clone()),
            layer: Some(6),
            def: None, // Explicitly UNHYDRATED!
            ..PersonTechRecord::default()
        },
    );
    p.main_tech = Some(unhyd_key.clone());

    // 2. Find a real Dao Way node carrying a scoped offensive mod AND one carrying a companion mod.
    let (way_scoped_id, way_scoped_lid) = g
        .dao_ways
        .iter()
        .find_map(|(_, wid, way)| {
            way.nodes.iter().find_map(|nd| {
                let row = nd.mod_row.and_then(|r| way.mods.get(r as usize))?;
                let has_off_scoped = row.iter().any(|m| {
                    !m.scope.is_empty()
                        && !m.stat.starts_with("companion_")
                        && !m.scope.iter().any(|s| s == "companion")
                        && !matches!(
                            m.stat.as_str(),
                            "resist_pct"
                                | "status_resist_pct"
                                | "damage_taken_pct"
                                | "evade_pct"
                                | "block_rating"
                                | "block_pct"
                                | "ward_resist_pct"
                                | "healing_taken_pct"
                                | "soul_res_pct"
                                | "timer_resist_pct"
                                | "convert_pct"
                        )
                });
                has_off_scoped.then(|| (wid.to_owned(), nd.local_id))
            })
        })
        .ok_or("no Dao Way node with scoped offensive mod found")?;
    let way_comp_opt = g.dao_ways.iter().find_map(|(_, wid, way)| {
        way.nodes.iter().find_map(|nd| {
            let row = nd.mod_row.and_then(|r| way.mods.get(r as usize))?;
            let has_comp = row.iter().any(|m| {
                m.stat.starts_with("companion_")
                    || m.scope
                        .iter()
                        .any(|s| matches!(s.as_str(), "companion" | "summon" | "creature"))
            });
            has_comp.then(|| (wid.to_owned(), nd.local_id))
        })
    });
    let mut way_nodes_obj = serde_json::Map::new();
    way_nodes_obj.insert(way_scoped_id.clone(), json!([way_scoped_lid]));
    if let Some((ref wcid, wclid)) = way_comp_opt {
        if let Some(arr) = way_nodes_obj.get_mut(wcid).and_then(Value::as_array_mut) {
            arr.push(json!(wclid));
        } else {
            way_nodes_obj.insert(wcid.clone(), json!([wclid]));
        }
    }
    p.way_nodes_open = Some(Value::Object(way_nodes_obj));

    // 3. Find a real Cluster Mastery option carrying a scoped offensive mod.
    let mastery_scoped_opt = g.dao_do_masteries.groups.values().find_map(|grp| {
        grp.options.iter().find_map(|opt| {
            let has_off_scoped = opt.mods.iter().any(|m| {
                !m.scope.is_empty()
                    && !m.stat.starts_with("companion_")
                    && !matches!(
                        m.stat.as_str(),
                        "resist_pct"
                            | "status_resist_pct"
                            | "damage_taken_pct"
                            | "evade_pct"
                            | "block_rating"
                            | "block_pct"
                            | "ward_resist_pct"
                            | "healing_taken_pct"
                            | "soul_res_pct"
                            | "timer_resist_pct"
                            | "convert_pct"
                    )
            });
            has_off_scoped.then(|| opt.id.clone())
        })
    });
    if let Some(ref mid) = mastery_scoped_opt {
        p.dao_do_masteries = Some(json!({ "1": mid }));
    }

    // 4. Find a real Technique Side-Tree template carrying a node with a scoped offensive mod.
    let side_tree_opt = g
        .dao_do_side_trees
        .templates
        .iter()
        .find_map(|(tid, tmpl)| {
            (tmpl.kind == "tech" || tid.starts_with("tech_")).then(|| {
                tmpl.nodes.iter().find_map(|nd| {
                    let has_off = nd.mods.iter().any(|m| {
                        !m.scope.is_empty()
                            && !m.stat.starts_with("companion_")
                            && !matches!(
                                m.stat.as_str(),
                                "resist_pct"
                                    | "status_resist_pct"
                                    | "damage_taken_pct"
                                    | "evade_pct"
                                    | "block_rating"
                                    | "block_pct"
                                    | "ward_resist_pct"
                                    | "healing_taken_pct"
                                    | "soul_res_pct"
                                    | "timer_resist_pct"
                                    | "convert_pct"
                            )
                    });
                    has_off.then(|| (tid.clone(), nd.id.clone()))
                })
            })?
        });
    if let Some((ref st_tmpl, ref st_nid)) = side_tree_opt {
        p.extras.insert(
            "side_tree_templates".to_owned(),
            json!({ &unhyd_key: st_tmpl }),
        );
        p.side_tree_ranks = Some(json!({
            format!("tech:{unhyd_key}"): { st_nid: 1 }
        }));
    }

    db.upsert_person(pid(1), p.clone());
    let session = SessionState {
        player_id: p.id.clone(),
        ..SessionState::default()
    };

    // Pure `analyze_person` + mapped `CharacterView.preflight`.
    let report = analyze_person(&p, &g, Some(&db), None);
    assert!(
        report.active_art_ids.contains(&expected_art_id)
            || report.stripped_art_ids.contains(&expected_art_id)
            || report
                .root_locked_arts
                .iter()
                .any(|l| l.art_id == expected_art_id),
        "unhydrated manual '{unhyd_key}' must extract ability '{expected_art_id}' via resolve_tech_template"
    );
    let expected_way_src = format!("way:{way_scoped_id}:{way_scoped_lid}");
    assert!(
        report
            .scoped_matches
            .iter()
            .any(|m| m.source_id == expected_way_src),
        "Way scoped mod '{expected_way_src}' must be ingested into scoped_matches"
    );
    if let Some((ref wcid, wclid)) = way_comp_opt {
        let expected_comp_src = format!("way:{wcid}:{wclid}");
        assert!(
            report
                .phantom_companion_sources
                .iter()
                .any(|s| s == &expected_comp_src),
            "Way companion mod '{expected_comp_src}' must flag phantom_companion_sources when no companion is active"
        );
    }
    if let Some(ref mid) = mastery_scoped_opt {
        let expected_m_src = format!("mastery:1:{mid}");
        assert!(
            report
                .scoped_matches
                .iter()
                .any(|m| m.source_id == expected_m_src),
            "Cluster Mastery scoped mod '{expected_m_src}' must be ingested"
        );
    }
    if let Some((_, ref st_nid)) = side_tree_opt {
        let expected_st_src = format!("side_tree:tech:{unhyd_key}:{st_nid}");
        assert!(
            report
                .scoped_matches
                .iter()
                .any(|m| m.source_id == expected_st_src),
            "Active Side-Tree scoped mod '{expected_st_src}' must be ingested"
        );
    }

    let cv = build_character_detail(Some(&p.id), &session, &db, Some(&g))
        .ok_or("CharacterView missing")?;
    let pf = cv.preflight.as_deref().ok_or("preflight missing")?;
    for sm in &pf.scoped_matches {
        for tok in &sm.scope {
            assert!(
                !RAW_VI_ELEMENT_SLUGS.contains(&tok.as_str()),
                "raw Vietnamese scope slug '{tok}' leaked onto PreflightScopedMatchDto.scope for {}",
                sm.source_id
            );
        }
        let labels = sm
            .scope_labels
            .as_ref()
            .ok_or("scope_labels must be populated")?;
        assert_eq!(labels.len(), sm.scope.len());
    }
    if !pf.phantom_companion_sources.is_empty() {
        let labels = pf
            .phantom_companion_labels
            .as_ref()
            .ok_or("phantom_companion_labels must accompany phantom_companion_sources")?;
        assert_eq!(labels.len(), pf.phantom_companion_sources.len());
        assert!(
            labels
                .iter()
                .all(|l| !l.starts_with("way:") && !l.starts_with("tree:")),
            "phantom_companion_labels must be human-readable, got {labels:?}"
        );
    }
    Ok(())
}

#[test]
fn t012_preflight_compact_detail_dead_healing_target_and_scope_slugs() -> Res {
    let g = gd()?;

    // Case A: Sequence-breaker / stance-suppression compact detail preservation + raw scope slugs
    // + technique-sourced dead healing target (`"fight"`).
    {
        let mut db = WorldDb::default();
        let mut p = make_base_person(1, "Detail Tester", 2)?;
        p.techniques.insert(
            "t_detail".to_owned(),
            PersonTechRecord {
                layer: Some(6),
                def: Some(Arc::new(PersonTechDefRecord {
                    tech_id: "t_detail".to_owned(),
                    name: "Verdant Thorn Manual".to_owned(),
                    tech_kind: "main".to_owned(),
                    passives: Some(vec![
                        json!({"stat": "attack_pct", "value": 12.0, "scope": ["hoa", "debuff"]}),
                        json!({"stat": "healing_pct", "value": 25.0, "scope": []}),
                    ]),
                    abilities: vec![
                        ItemAbilityEntry {
                            ability_id: "rooted-form".to_owned(),
                            unlock_layer: 1.0,
                        },
                        ItemAbilityEntry {
                            ability_id: "thorn-rain".to_owned(),
                            unlock_layer: 1.0,
                        },
                    ],
                    ..PersonTechDefRecord::default()
                })),
                ..PersonTechRecord::default()
            },
        );
        p.main_tech = Some("t_detail".to_owned());
        db.upsert_person(pid(1), p.clone());
        let session = SessionState {
            player_id: p.id.clone(),
            ..SessionState::default()
        };
        let cv = build_character_detail(Some(&p.id), &session, &db, Some(&g))
            .ok_or("CharacterView missing")?;
        let pf = cv.preflight.as_deref().ok_or("preflight missing")?;

        assert!(
            pf.dead_healing,
            "25% healing_pct with 0 heals must flag dead_healing"
        );
        assert_eq!(
            pf.dead_healing_target.as_deref(),
            Some("fight"),
            "technique-sourced dead healing must target 'fight'"
        );
        let sc = pf
            .scoped_matches
            .iter()
            .find(|m| m.source_id == "t_detail")
            .ok_or("tech scoped match missing")?;
        assert_eq!(sc.source_name, "Verdant Thorn Manual");
        assert_eq!(sc.scope, vec!["fire".to_owned(), "debuff".to_owned()]);
        assert_eq!(
            sc.scope_labels.as_deref(),
            Some(&["Fire".to_owned(), "Debuff".to_owned()][..])
        );
        assert!(
            pf.clock_conflict_summaries
                .iter()
                .any(|s| s.contains("suppresses")),
            "non-window clock conflict must retain suppression detail, got {:?}",
            pf.clock_conflict_summaries
        );
        assert_eq!(
            pf.clock_conflict_details.as_deref(),
            Some(pf.clock_conflict_summaries.as_slice())
        );

        // Legacy BuildPreflightDto JSON omitting new T-012 optional fields deserializes cleanly.
        let mut wire = serde_json::to_value(pf).map_err(|e| e.to_string())?;
        if let Some(obj) = wire.as_object_mut() {
            obj.remove("dead_healing_target");
            obj.remove("phantom_companion_labels");
            obj.remove("clock_conflict_details");
        }
        let legacy: BuildPreflightDto = serde_json::from_value(wire).map_err(|e| e.to_string())?;
        assert_eq!(legacy.dead_healing_target, None);
        assert_eq!(legacy.phantom_companion_labels, None);
        assert_eq!(legacy.clock_conflict_details, None);
    }

    // Case B: Item-sourced dead healing must target `"inventory"`.
    {
        let mut db = WorldDb::default();
        let mut p = make_base_person(1, "Item Heal Tester", 2)?;
        let item_rec = ItemRecord {
            id: iid(77).to_string(),
            name: Some("Jade Salve Pendant".to_owned()),
            owner_id: Some(p.id.clone()),
            kind: Some("artifact".to_owned()),
            affixes: Some(json!([{"stat": "healing_pct", "value": 24.0}])),
            ..ItemRecord::default()
        };
        db.upsert_item(iid(77), item_rec);
        p.equipped = Some(json!({"relic_0": iid(77).to_string()}));
        db.upsert_person(pid(1), p.clone());
        let rep = analyze_person(&p, &g, Some(&db), None);
        assert!(rep.dead_healing);
        assert_eq!(rep.dead_healing_target.as_deref(), Some("inventory"));
    }

    // Case C: Dao Do tree-sourced dead healing must target `"dao_do"`.
    if let Some(heal_node) = g.dao_do_map.nodes.iter().find(|n| {
        n.mods
            .iter()
            .any(|m| m.stat == "healing_pct" && m.scope.is_empty() && m.value >= 10.0)
    }) {
        let mut db = WorldDb::default();
        let mut p = make_base_person(1, "Tree Heal Tester", 2)?;
        p.tree_nodes = vec![heal_node.id];
        db.upsert_person(pid(1), p.clone());
        let rep = analyze_person(&p, &g, Some(&db), None);
        assert!(rep.dead_healing);
        assert_eq!(rep.dead_healing_target.as_deref(), Some("dao_do"));
    }
    Ok(())
}

#[test]
fn t015_fight_playback_emits_per_side_missed_casts_fatigue_and_shield_soak() -> Res {
    let g = gd()?;
    let mut db = WorldDb::default();
    let mut p_a = make_base_person(1, "Iron Body Monk", 2)?;
    let mut p_b = make_base_person(2, "Crimson Duelist", 2)?;

    // Give Side A explicit body_shield + ward gear so both body_shield_max/soaked & ward_shield_soaked exercise cleanly.
    let body_item = ItemRecord {
        id: iid(91).to_string(),
        name: Some("Iron Body Mantle".to_owned()),
        owner_id: Some(p_a.id.clone()),
        kind: Some("artifact".to_owned()),
        base: Some("giap".to_owned()),
        affixes: Some(json!([{"stat": "body_shield_pct", "value": 40.0}])),
        ..ItemRecord::default()
    };
    db.upsert_item(iid(91), body_item);
    p_a.equipped = Some(json!({"body_gear": iid(91).to_string()}));
    p_a.diagram = Some(PersonDiagramRecord {
        diagram_id: Some("truong_xa".to_owned()),
        level: 3,
        lay: true,
        ..PersonDiagramRecord::default()
    });
    db.upsert_person(pid(1), p_a.clone());
    db.upsert_person(pid(2), p_b.clone());

    let session = SessionState {
        player_id: p_a.id.clone(),
        ..SessionState::default()
    };
    let pb = run_live_practice_fight(
        "t015_live_duel".to_owned(),
        Some(&p_b.id),
        15_015,
        &session,
        &db,
        &g,
    )?;

    // Verify exact log-reconciled ward_shield_soaked & body_shield_soaked per side!
    let sum_soak = |target_side: &str, idx: usize| -> f64 {
        pb.log_rows
            .iter()
            .filter(|r| {
                r.kind == "hit"
                    && r.other
                        .as_deref()
                        .unwrap_or(if r.side == "A" { "B" } else { "A" })
                        == target_side
            })
            .filter_map(|r| r.values.get(idx).copied())
            .filter(|v| v.is_finite() && *v > 0.0)
            .sum()
    };
    let want_a_ward = sum_soak("A", 7);
    let want_a_body = sum_soak("A", 8);
    let want_b_ward = sum_soak("B", 7);
    let want_b_body = sum_soak("B", 8);

    assert!(
        pb.side_a.body_shield_max.unwrap_or(0.0) > 0.0,
        "Side A with +40% body_shield_pct must emit positive body_shield_max, got {:?}",
        pb.side_a.body_shield_max
    );
    assert!(
        (pb.side_a.ward_shield_soaked.unwrap_or(-1.0) - want_a_ward).abs() < 1e-6,
        "side_a.ward_shield_soaked must match sum(row.values[7]) for hits targeting A"
    );
    assert!(
        (pb.side_a.body_shield_soaked.unwrap_or(-1.0) - want_a_body).abs() < 1e-6,
        "side_a.body_shield_soaked must match sum(row.values[8]) for hits targeting A"
    );
    assert!(
        (pb.side_b.ward_shield_soaked.unwrap_or(-1.0) - want_b_ward).abs() < 1e-6,
        "side_b.ward_shield_soaked must match sum(row.values[7]) for hits targeting B"
    );
    assert!(
        (pb.side_b.body_shield_soaked.unwrap_or(-1.0) - want_b_body).abs() < 1e-6,
        "side_b.body_shield_soaked must match sum(row.values[8]) for hits targeting B"
    );

    // Verify per-side fatigue attribution matches `LogRowDto { kind: "fatigue", side }`.
    for (side_lbl, look) in [("A", &pb.side_a), ("B", &pb.side_b)] {
        let fat_rows: Vec<&sim_api::LogRowDto> = pb
            .log_rows
            .iter()
            .filter(|r| r.kind == "fatigue" && r.side == side_lbl)
            .collect();
        assert_eq!(look.fatigue_ticks, Some(fat_rows.len() as u32));
        assert_eq!(
            look.first_fatigue_ms,
            fat_rows.first().map(|r| r.t_ms),
            "side {side_lbl} first_fatigue_ms must strictly match side {side_lbl} fatigue rows"
        );
    }

    // Verify every MissedCastDto carries structured `by_reason` matching side-scoped totals.
    for (side_lbl, look) in [("A", &pb.side_a), ("B", &pb.side_b)] {
        let mut agg: BTreeMap<String, u32> = BTreeMap::new();
        for mc in pb.missed_casts.iter().filter(|m| m.side == side_lbl) {
            let br = mc
                .by_reason
                .as_ref()
                .ok_or("MissedCastDto.by_reason must be populated when count > 0")?;
            let sum: u32 = br.values().copied().sum();
            assert_eq!(sum, mc.count);
            for (k, &v) in br {
                *agg.entry(k.clone()).or_insert(0) += v;
            }
        }
        let expected = (!agg.is_empty()).then_some(agg);
        assert_eq!(look.missed_casts_by_reason, expected);
    }

    // Legacy FighterLookDto JSON omitting all 8 T-015 additive fields deserializes cleanly.
    let mut wire = serde_json::to_value(&*pb.side_a).map_err(|e| e.to_string())?;
    if let Some(obj) = wire.as_object_mut() {
        for k in [
            "body_shield_max",
            "body_shield_soaked",
            "ward_shield_soaked",
            "fatigue_damage",
            "first_fatigue_ms",
            "fatigue_ticks",
            "first_qi_dry_ms",
            "missed_casts_by_reason",
        ] {
            obj.remove(k);
        }
    }
    let legacy: FighterLookDto = serde_json::from_value(wire).map_err(|e| e.to_string())?;
    assert_eq!(legacy.body_shield_max, None);
    assert_eq!(legacy.body_shield_soaked, None);
    assert_eq!(legacy.ward_shield_soaked, None);
    assert_eq!(legacy.fatigue_damage, None);
    assert_eq!(legacy.first_fatigue_ms, None);
    assert_eq!(legacy.fatigue_ticks, None);
    assert_eq!(legacy.first_qi_dry_ms, None);
    assert_eq!(legacy.missed_casts_by_reason, None);

    // Silence unused-mut lint on p_b by checking its name.
    p_b.name.push_str(" Verified");
    assert!(p_b.name.ends_with("Verified"));
    Ok(())
}

#[test]
fn t015_sample_spar_and_live_duel_preserve_side_scoped_telemetry_over_wire() -> Res {
    use sim_api::{Command, U64Str};

    let g = gd()?;
    let mut host = SimHost::new(15_999);
    host.attach_game_data(g.clone());
    let place: PlaceRecord = serde_json::from_value(json!({
        "id": "l1", "name": "Autopsy Pavilion", "kind": "town"
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid(1), place);

    let mut p1 = make_base_person(1, "Body Shield Tester", 2)?;
    let body_item = ItemRecord {
        id: iid(95).to_string(),
        name: Some("Stone Shell Cuirass".to_owned()),
        owner_id: Some(p1.id.clone()),
        kind: Some("artifact".to_owned()),
        base: Some("giap".to_owned()),
        affixes: Some(json!([{"stat": "body_shield_pct", "value": 35.0}])),
        ..ItemRecord::default()
    };
    host.db_mut().upsert_item(iid(95), body_item);
    p1.equipped = Some(json!({"body_gear": iid(95).to_string()}));
    host.db_mut().upsert_person(pid(1), p1);
    host.db_mut().rebuild_indices();
    host.session_mut().player_id = "p1".to_owned();

    let req = WireRequest::Command {
        command: Command::RunPracticeFight {
            opponent_id: None,
            seed: U64Str::from_u64(15_999),
            opponent_tier: Some("typical".to_owned()),
            exclude_consumables: Some(true),
        },
        locale: Some("en".to_owned()),
    };
    let Reply::FightPlayback(pb) =
        decode(&host.post(&serde_json::to_vec(&req).unwrap_or_default()))
    else {
        return Err("expected FightPlayback from Sample Spar".into());
    };

    assert!(
        pb.side_a.body_shield_max.unwrap_or(0.0) > 0.0,
        "Sample Spar side_a must expose positive body_shield_max"
    );
    assert!(pb.side_a.body_shield_soaked.is_some());
    assert!(pb.side_a.ward_shield_soaked.is_some());
    assert!(pb.side_a.fatigue_damage.is_some());
    assert!(pb.side_a.fatigue_ticks.is_some());
    assert!(pb.side_b.body_shield_soaked.is_some());
    assert!(pb.side_b.ward_shield_soaked.is_some());
    assert!(pb.side_b.fatigue_damage.is_some());
    assert!(pb.side_b.fatigue_ticks.is_some());

    for (side_lbl, look) in [("A", &pb.side_a), ("B", &pb.side_b)] {
        let mut agg: BTreeMap<String, u32> = BTreeMap::new();
        for mc in pb.missed_casts.iter().filter(|m| m.side == side_lbl) {
            if let Some(br) = mc.by_reason.as_ref() {
                for (k, &v) in br {
                    *agg.entry(k.clone()).or_insert(0) += v;
                }
            }
        }
        let expected = (!agg.is_empty()).then_some(agg);
        assert_eq!(look.missed_casts_by_reason, expected);
    }
    Ok(())
}

#[test]
fn t039_combat_benchmark_supports_peer_plus_one_and_ladder_tier_modes() -> Res {
    let g = gd()?;
    let mut host = SimHost::new(39_039);
    host.attach_game_data(g.clone());
    let place: PlaceRecord = serde_json::from_value(json!({
        "id": "l1", "name": "Benchmark Arena", "kind": "town"
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid(1), place);

    let p1 = make_base_person(1, "Foundation Benchmarker", 1)?;
    let p_max = make_base_person(2, "Deity Realm Elder", 4)?;
    host.db_mut().upsert_person(pid(1), p1);
    host.db_mut().upsert_person(pid(2), p_max);
    host.db_mut().rebuild_indices();
    host.session_mut().player_id = "p1".to_owned();

    let hash0 = host.sim_hash();

    // 1. Default (`tier_mode: None`) runs `"peer"` at realm 1 and caches cleanly.
    let Reply::CombatBenchmark(peer_1) = query_view(
        &mut host,
        ViewReq::CombatBenchmark {
            person_id: None,
            samples: Some(4),
            tier_mode: None,
        },
    ) else {
        return Err("expected CombatBenchmark (peer)".into());
    };
    assert!(peer_1.ok, "peer failed: {peer_1:?}");
    assert!(!peer_1.cached);
    assert_eq!(peer_1.tier_mode.as_deref(), Some("peer"));
    assert_eq!(peer_1.realm_index, 1);
    assert_eq!(peer_1.target_realm_index, Some(1));
    assert!(peer_1.typical.is_some() && peer_1.top_end.is_some());
    assert!(peer_1.ladder_steps.is_none());

    let Reply::CombatBenchmark(peer_2) = query_view(
        &mut host,
        ViewReq::CombatBenchmark {
            person_id: None,
            samples: Some(4),
            tier_mode: Some("peer".to_owned()),
        },
    ) else {
        return Err("expected cached CombatBenchmark (peer)".into());
    };
    assert!(peer_2.ok && peer_2.cached);
    assert_eq!(peer_2.typical, peer_1.typical);

    // 2. `"plus_one"` evaluates against Realm 2 (+1 Realm) and does NOT collide with `"peer"` cache.
    let Reply::CombatBenchmark(plus_1) = query_view(
        &mut host,
        ViewReq::CombatBenchmark {
            person_id: None,
            samples: Some(4),
            tier_mode: Some("plus_one".to_owned()),
        },
    ) else {
        return Err("expected CombatBenchmark (plus_one)".into());
    };
    assert!(plus_1.ok, "plus_one failed: {plus_1:?}");
    assert!(!plus_1.cached, "plus_one must not collide with peer cache");
    assert_eq!(plus_1.tier_mode.as_deref(), Some("plus_one"));
    assert_eq!(plus_1.realm_index, 1);
    assert_eq!(plus_1.target_realm_index, Some(2));
    assert!(plus_1.typical.is_some() && plus_1.top_end.is_some());
    assert!(plus_1.ladder_steps.is_none());

    // Max-realm fighter requesting `"plus_one"` must fail cleanly with explicit reason.
    let Reply::CombatBenchmark(plus_max) = query_view(
        &mut host,
        ViewReq::CombatBenchmark {
            person_id: Some("p2".to_owned()),
            samples: Some(4),
            tier_mode: Some("plus_one".to_owned()),
        },
    ) else {
        return Err("expected CombatBenchmark (max_realm_no_plus_one)".into());
    };
    assert!(!plus_max.ok);
    assert_eq!(plus_max.reason.as_deref(), Some("max_realm_no_plus_one"));
    assert_eq!(plus_max.tier_mode.as_deref(), Some("plus_one"));

    // 3. `"ladder"` evaluates all 5 realm rungs (0..=4) cleanly & mirrors own realm on top-level buckets.
    let Reply::CombatBenchmark(ladder_1) = query_view(
        &mut host,
        ViewReq::CombatBenchmark {
            person_id: None,
            samples: Some(3),
            tier_mode: Some("ladder".to_owned()),
        },
    ) else {
        return Err("expected CombatBenchmark (ladder)".into());
    };
    assert!(ladder_1.ok, "ladder failed: {ladder_1:?}");
    assert!(!ladder_1.cached);
    assert_eq!(ladder_1.tier_mode.as_deref(), Some("ladder"));
    assert_eq!(ladder_1.realm_index, 1);
    assert_eq!(ladder_1.target_realm_index, Some(4));
    let steps = ladder_1
        .ladder_steps
        .as_ref()
        .ok_or("ladder_steps must be populated in ladder mode")?;
    assert_eq!(steps.len(), 5, "ladder must span all 5 realms 0..=4");
    for (idx, step) in steps.iter().enumerate() {
        assert_eq!(step.realm_index, idx as i32);
        assert!(!step.realm_name.trim().is_empty());
        assert!(step.typical.ok && step.top_end.ok);
        assert_eq!(step.typical.samples, 3);
        assert_eq!(step.top_end.samples, 3);
    }
    assert_eq!(ladder_1.typical.as_ref(), Some(&steps[1].typical));
    assert_eq!(ladder_1.top_end.as_ref(), Some(&steps[1].top_end));

    // Second ladder call hits cache.
    let Reply::CombatBenchmark(ladder_2) = query_view(
        &mut host,
        ViewReq::CombatBenchmark {
            person_id: None,
            samples: Some(3),
            tier_mode: Some("ladder".to_owned()),
        },
    ) else {
        return Err("expected cached CombatBenchmark (ladder)".into());
    };
    assert!(ladder_2.ok && ladder_2.cached);
    assert_eq!(ladder_2.ladder_steps, ladder_1.ladder_steps);

    // 4. Invalid `tier_mode` returns clean failure.
    let Reply::CombatBenchmark(bad) = query_view(
        &mut host,
        ViewReq::CombatBenchmark {
            person_id: None,
            samples: Some(4),
            tier_mode: Some("celestial".to_owned()),
        },
    ) else {
        return Err("expected CombatBenchmark (invalid_tier_mode)".into());
    };
    assert!(!bad.ok);
    assert_eq!(bad.reason.as_deref(), Some("invalid_tier_mode"));

    // 5. Legacy JSON omitting `tier_mode` / `target_realm_index` / `ladder_steps` roundtrips cleanly.
    let mut wire = serde_json::to_value(&*peer_1).map_err(|e| e.to_string())?;
    if let Some(obj) = wire.as_object_mut() {
        obj.remove("tier_mode");
        obj.remove("target_realm_index");
        obj.remove("ladder_steps");
    }
    let legacy: CombatBenchmarkView = serde_json::from_value(wire).map_err(|e| e.to_string())?;
    assert_eq!(legacy.tier_mode, None);
    assert_eq!(legacy.target_realm_index, None);
    assert_eq!(legacy.ladder_steps, None);

    // Zero world/RNG mutation across all benchmark runs.
    assert_eq!(host.sim_hash(), hash0);
    Ok(())
}

#[test]
fn t012_rc01_art_basic_weapon_gear_and_debuff_scopes_avoid_false_inactive() -> Res {
    let g = gd()?;
    let mut db = WorldDb::default();
    let mut p = make_base_person(1, "Scope Parity Cultivator", 2)?;
    p.techniques.insert(
        "t_main".to_owned(),
        PersonTechRecord {
            layer: Some(6),
            def: Some(Arc::new(PersonTechDefRecord {
                tech_id: "t_main".to_owned(),
                name: "Blazing Sword Manual".to_owned(),
                tech_kind: "main".to_owned(),
                passives: Some(vec![
                    json!({"stat": "attack_pct", "value": 10.0, "scope": ["spear"]}),
                ]),
                abilities: vec![
                    ItemAbilityEntry {
                        ability_id: "quick-draw-cut".to_owned(),
                        unlock_layer: 1.0,
                    },
                    ItemAbilityEntry {
                        ability_id: "ash-feather-gale".to_owned(),
                        unlock_layer: 1.0,
                    },
                ],
                ..PersonTechDefRecord::default()
            })),
            ..PersonTechRecord::default()
        },
    );
    p.main_tech = Some("t_main".to_owned());
    p.way_nodes_open = Some(json!({
        "si": [1],
        "dai": [70],
        "chuy": [40, 56],
        "phien": [40]
    }));
    p.dao_do_masteries = Some(json!({ "1": "crit_spirit_return" }));
    p.tree_nodes = vec![2042];
    db.upsert_person(pid(1), p.clone());
    let session = SessionState {
        player_id: p.id.clone(),
        ..SessionState::default()
    };

    let cv = build_character_detail(Some(&p.id), &session, &db, Some(&g))
        .ok_or("CharacterView missing")?;
    let pf = cv.preflight.as_deref().ok_or("preflight missing")?;

    // 1. way:si:1 (scope: ["art"]) matches both active arts and is NOT inactive.
    let si1 = pf
        .scoped_matches
        .iter()
        .find(|m| m.source_id == "way:si:1")
        .ok_or("way:si:1 missing from scoped_matches")?;
    assert_eq!(si1.scope, vec!["art".to_owned()]);
    assert_eq!(si1.matched_art_count, 2);
    assert!(!si1.inactive);

    // 2. mastery:1:crit_spirit_return (crit_damage_pct, scope: ["art"]) matches both active arts.
    let mast_art = pf
        .scoped_matches
        .iter()
        .find(|m| m.source_id == "mastery:1:crit_spirit_return" && m.stat == "crit_damage_pct")
        .ok_or("mastery:1:crit_spirit_return crit_damage_pct missing")?;
    assert_eq!(mast_art.matched_art_count, 2);
    assert!(!mast_art.inactive);

    // 3. tree:2042 (scope: ["fire", "debuff"]) matches ash-feather-gale.
    let t2042 = pf
        .scoped_matches
        .iter()
        .find(|m| m.source_id == "tree:2042")
        .ok_or("tree:2042 missing from scoped_matches")?;
    assert_eq!(t2042.scope, vec!["fire".to_owned(), "debuff".to_owned()]);
    assert_eq!(t2042.matched_art_count, 1);
    assert_eq!(t2042.matched_art_ids, vec!["ash-feather-gale".to_owned()]);
    assert!(!t2042.inactive);

    // 4. Non-art scopes/stats (basic, weapon, artifact_attack_pct) never emit inactive == true.
    for non_art_src in ["way:dai:70", "way:chuy:40", "way:chuy:56", "way:phien:40"] {
        assert!(
            !pf.scoped_matches
                .iter()
                .any(|m| m.source_id == non_art_src && m.inactive),
            "{non_art_src} must not emit false inactive=true"
        );
    }

    // 5. Negative control 1: dead spear passive on t_main MUST still report inactive=true.
    let spear_dead = pf
        .scoped_matches
        .iter()
        .find(|m| m.source_id == "t_main" && m.scope == vec!["spear".to_owned()])
        .ok_or("t_main spear passive missing")?;
    assert_eq!(spear_dead.matched_art_count, 0);
    assert!(spear_dead.inactive);

    // 6. Negative control 2 (0 active arts): way:si:1 (scope: ["art"]) MUST report inactive=true.
    let mut p0 = p.clone();
    p0.main_tech = None;
    p0.way_nodes_open = Some(json!({ "si": [1] }));
    p0.dao_do_masteries = None;
    p0.tree_nodes.clear();
    db.upsert_person(pid(1), p0.clone());
    let cv0 = build_character_detail(Some(&p0.id), &session, &db, Some(&g))
        .ok_or("CharacterView (0 arts) missing")?;
    let pf0 = cv0
        .preflight
        .as_deref()
        .ok_or("preflight (0 arts) missing")?;
    assert_eq!(pf0.active_art_ids.len(), 0);
    let si1_zero = pf0
        .scoped_matches
        .iter()
        .find(|m| m.source_id == "way:si:1")
        .ok_or("way:si:1 missing when 0 active arts")?;
    assert_eq!(si1_zero.matched_art_count, 0);
    assert!(si1_zero.inactive);
    Ok(())
}

#[test]
fn t012_rc02_healing_pct_syncs_with_dead_healing_and_respects_way_and_tree_scaling() -> Res {
    let g = gd()?;

    // Subcase 1: Technique-passive `fight_only` sync.
    {
        let mut db = WorldDb::default();
        let mut p = make_base_person(1, "Tech Heal Sync", 2)?;
        p.techniques.insert(
            "t_heal".to_owned(),
            PersonTechRecord {
                layer: Some(6),
                def: Some(Arc::new(PersonTechDefRecord {
                    tech_id: "t_heal".to_owned(),
                    name: "Empty Vitality Manual".to_owned(),
                    tech_kind: "main".to_owned(),
                    passives: Some(vec![json!({"stat": "healing_pct", "value": 25.0})]),
                    ..PersonTechDefRecord::default()
                })),
                ..PersonTechRecord::default()
            },
        );
        p.main_tech = Some("t_heal".to_owned());
        db.upsert_person(pid(1), p.clone());
        let session = SessionState {
            player_id: p.id.clone(),
            ..SessionState::default()
        };
        let cv = build_character_detail(Some(&p.id), &session, &db, Some(&g))
            .ok_or("CharacterView missing")?;
        let pf = cv.preflight.as_deref().ok_or("preflight missing")?;
        assert!(pf.dead_healing);
        assert_eq!(pf.dead_healing_target.as_deref(), Some("fight"));
        assert!(
            (pf.healing_pct.unwrap_or(-1.0) - 25.0).abs() < 1e-6,
            "expected healing_pct=25.0, got {:?}",
            pf.healing_pct
        );

        // Subcase 2b: Add controlled item affix (+24%) + item_defence side-tree mend_2:2 (+8% in StatSheet)
        // -> total 25 + 24 + 8 = 57.0 (neither missing fight_only nor double-counting mend_2).
        let mut it = ItemRecord {
            id: iid(50).to_string(),
            name: Some("Jade Mend Band".to_owned()),
            owner_id: Some(p.id.clone()),
            kind: Some("artifact".to_owned()),
            grade: Some(1),
            affixes: Some(json!([{"stat": "healing_pct", "value": 24.0}])),
            ..ItemRecord::default()
        };
        it.extras
            .insert("side_tree_template".to_owned(), json!("item_defence"));
        db.upsert_item(iid(50), it);
        p.equipped = Some(json!({"ring": iid(50).to_string()}));
        p.side_tree_ranks = Some(json!({
            format!("item:{}", iid(50)): { "mend_2": 2 }
        }));
        db.upsert_person(pid(1), p.clone());
        let cv2 = build_character_detail(Some(&p.id), &session, &db, Some(&g))
            .ok_or("CharacterView (combined) missing")?;
        let pf2 = cv2
            .preflight
            .as_deref()
            .ok_or("preflight (combined) missing")?;
        assert!(pf2.dead_healing);
        assert!(
            (pf2.healing_pct.unwrap_or(-1.0) - 57.0).abs() < 1e-6,
            "expected 25 + 24 + 8 = 57.0, got {:?}",
            pf2.healing_pct
        );

        // Subcase 2a: Item-affix-only (+24.0) emits healing_pct == 24.0 & target == "inventory".
        p.main_tech = None;
        p.side_tree_ranks = None;
        db.upsert_person(pid(1), p.clone());
        let cv3 = build_character_detail(Some(&p.id), &session, &db, Some(&g))
            .ok_or("CharacterView (item only) missing")?;
        let pf3 = cv3
            .preflight
            .as_deref()
            .ok_or("preflight (item only) missing")?;
        assert!(pf3.dead_healing);
        assert_eq!(pf3.dead_healing_target.as_deref(), Some("inventory"));
        assert!(
            (pf3.healing_pct.unwrap_or(-1.0) - 24.0).abs() < 1e-6,
            "expected 24.0, got {:?}",
            pf3.healing_pct
        );
    }

    // Subcase 3: Avatar 5th Way 0.5 scaling (an_oai:112 = 16.0 -> 8.0 < 10.0).
    {
        let mut db = WorldDb::default();
        let mut p = make_base_person(1, "Avatar Way Tester", 2)?;
        p.ways_unlocked = Some(json!(["an_oai"]));
        p.avatar_way_id = Some("an_oai".to_owned());
        p.way_nodes_open = Some(json!({ "an_oai": [112] }));
        db.upsert_person(pid(1), p.clone());
        let session = SessionState {
            player_id: p.id.clone(),
            ..SessionState::default()
        };

        let rep = analyze_person(&p, &g, Some(&db), None);
        assert!(
            !rep.dead_healing,
            "avatar 0.5x -> 8.0 < 10.0 must not flag dead_healing"
        );
        assert!(
            (rep.healing_pct - 8.0).abs() < 1e-4,
            "got {}",
            rep.healing_pct
        );

        let cv = build_character_detail(Some(&p.id), &session, &db, Some(&g))
            .ok_or("CharacterView (avatar way) missing")?;
        let pf = cv.preflight.as_deref().ok_or("preflight missing")?;
        assert!(!pf.dead_healing);
        assert!((pf.healing_pct.unwrap_or(-1.0) - 8.0).abs() < 1e-4);

        // Negative control: unset avatar_way_id -> full 16.0 >= 10.0 flags dead_healing.
        p.avatar_way_id = None;
        db.upsert_person(pid(1), p.clone());
        let rep_full = analyze_person(&p, &g, Some(&db), None);
        assert!(rep_full.dead_healing);
        assert!((rep_full.healing_pct - 16.0).abs() < 1e-4);
        let cv_full = build_character_detail(Some(&p.id), &session, &db, Some(&g))
            .ok_or("CharacterView (full way) missing")?;
        let pf_full = cv_full.preflight.as_deref().ok_or("preflight missing")?;
        assert!(pf_full.dead_healing);
        assert!((pf_full.healing_pct.unwrap_or(-1.0) - 16.0).abs() < 1e-4);
    }

    // Subcase 4: Absent-element Dao Do area_scale (0.25): kim-only + node 2922 (el:hoa, 10.0 -> 2.5).
    {
        let mut db = WorldDb::default();
        let mut p = make_base_person(1, "Absent Element Tree Tester", 2)?;
        p.linh_can = Some(json!({"elements": {"kim": 80.0}}));
        p.tree_nodes = vec![2922];
        db.upsert_person(pid(1), p.clone());
        let session = SessionState {
            player_id: p.id.clone(),
            ..SessionState::default()
        };

        let rep = analyze_person(&p, &g, Some(&db), None);
        assert!(!rep.dead_healing, "absent el:hoa 0.25x -> 2.5 < 10.0");
        assert!(
            (rep.healing_pct - 2.5).abs() < 1e-4,
            "got {}",
            rep.healing_pct
        );

        let cv = build_character_detail(Some(&p.id), &session, &db, Some(&g))
            .ok_or("CharacterView (absent element) missing")?;
        let pf = cv.preflight.as_deref().ok_or("preflight missing")?;
        assert!(!pf.dead_healing);
        assert!((pf.healing_pct.unwrap_or(-1.0) - 2.5).abs() < 1e-4);
    }

    // Subcase 5: cluster_amp_pct parity between sheet: None and sheet: Some (2929 + fire_cluster_amp -> 10.0).
    {
        let mut db = WorldDb::default();
        let mut p = make_base_person(1, "Cluster Amp Tester", 2)?;
        p.linh_can = Some(json!({"elements": {"hoa": 50.0}}));
        p.tree_nodes = vec![2929];
        p.dao_do_masteries = Some(json!({ "9151": "fire_cluster_amp" }));
        db.upsert_person(pid(1), p.clone());
        let session = SessionState {
            player_id: p.id.clone(),
            ..SessionState::default()
        };

        let rep = analyze_person(&p, &g, Some(&db), None);
        assert!(
            rep.dead_healing,
            "8.0 * 1.25 = 10.0 must flag dead_healing (sheet: None)"
        );
        assert!(
            (rep.healing_pct - 10.0).abs() < 1e-4,
            "got {}",
            rep.healing_pct
        );

        let cv = build_character_detail(Some(&p.id), &session, &db, Some(&g))
            .ok_or("CharacterView (cluster amp) missing")?;
        let pf = cv.preflight.as_deref().ok_or("preflight missing")?;
        assert!(pf.dead_healing);
        assert!((pf.healing_pct.unwrap_or(-1.0) - 10.0).abs() < 1e-4);
    }
    Ok(())
}

#[test]
fn t012_rc03_clock_conflict_summaries_never_emit_false_inequality_or_stripped_read_aloud() -> Res {
    let g = gd()?;

    // Subcase 1: pot_finished_window missing partner (cd <= 8.5s) -> NO "> 8.5s", mentions Fire & Water.
    {
        let mut db = WorldDb::default();
        let mut p = make_base_person(1, "Pot Partner Tester", 2)?;
        p.techniques.insert(
            "t_pot".to_owned(),
            PersonTechRecord {
                layer: Some(6),
                def: Some(Arc::new(PersonTechDefRecord {
                    tech_id: "t_pot".to_owned(),
                    name: "Half Kettle Manual".to_owned(),
                    tech_kind: "main".to_owned(),
                    abilities: vec![
                        ItemAbilityEntry {
                            ability_id: "the-pot-is-finished".to_owned(),
                            unlock_layer: 1.0,
                        },
                        ItemAbilityEntry {
                            ability_id: "ash-feather-gale".to_owned(),
                            unlock_layer: 1.0,
                        },
                    ],
                    ..PersonTechDefRecord::default()
                })),
                ..PersonTechRecord::default()
            },
        );
        p.main_tech = Some("t_pot".to_owned());
        db.upsert_person(pid(1), p.clone());
        let session = SessionState {
            player_id: p.id.clone(),
            ..SessionState::default()
        };
        let cv = build_character_detail(Some(&p.id), &session, &db, Some(&g))
            .ok_or("CharacterView missing")?;
        let pf = cv.preflight.as_deref().ok_or("preflight missing")?;
        let line = pf
            .clock_conflict_summaries
            .iter()
            .find(|s| s.contains("The Pot Is Finished"))
            .ok_or("The Pot Is Finished clock summary missing")?;
        assert!(
            !line.contains("> 8.5s"),
            "missing-partner summary must not claim false inequality: {line}"
        );
        assert!(
            line.contains("Fire") && line.contains("Water"),
            "got: {line}"
        );
        assert_eq!(
            pf.clock_conflict_details.as_deref(),
            Some(pf.clock_conflict_summaries.as_slice())
        );

        // Subcase 2: genuine slow CD (-20% art_speed_pct -> 10.0s > 8.5s).
        if let Some(tr) = p.techniques.get_mut("t_pot")
            && let Some(def) = tr.def.as_mut()
        {
            Arc::make_mut(def).passives = Some(vec![
                json!({"stat": "art_speed_pct", "value": -20.0, "scope": ["art"]}),
            ]);
        }
        db.upsert_person(pid(1), p.clone());
        let cv2 = build_character_detail(Some(&p.id), &session, &db, Some(&g))
            .ok_or("CharacterView (slow pot) missing")?;
        let pf2 = cv2.preflight.as_deref().ok_or("preflight missing")?;
        let slow_line = pf2
            .clock_conflict_summaries
            .iter()
            .find(|s| s.contains("The Pot Is Finished"))
            .ok_or("slow pot summary missing")?;
        assert!(slow_line.contains("(10.0s > 8.5s)"), "got: {slow_line}");
        assert_eq!(
            pf2.clock_conflict_details.as_deref(),
            Some(pf2.clock_conflict_summaries.as_slice())
        );
    }

    // Subcase 3: read_aloud_window with 0 soul arts (cd == INFINITY).
    {
        let mut db = WorldDb::default();
        let mut p = make_base_person(1, "Read Aloud Tester", 2)?;
        p.techniques.insert(
            "t_read".to_owned(),
            PersonTechRecord {
                layer: Some(6),
                def: Some(Arc::new(PersonTechDefRecord {
                    tech_id: "t_read".to_owned(),
                    name: "Chantless Manual".to_owned(),
                    tech_kind: "main".to_owned(),
                    abilities: vec![ItemAbilityEntry {
                        ability_id: "quick-draw-cut".to_owned(),
                        unlock_layer: 1.0,
                    }],
                    effects: vec![json!("Read Aloud")],
                    ..PersonTechDefRecord::default()
                })),
                ..PersonTechRecord::default()
            },
        );
        p.main_tech = Some("t_read".to_owned());
        db.upsert_person(pid(1), p.clone());
        let session = SessionState {
            player_id: p.id.clone(),
            ..SessionState::default()
        };
        let cv = build_character_detail(Some(&p.id), &session, &db, Some(&g))
            .ok_or("CharacterView missing")?;
        let pf = cv.preflight.as_deref().ok_or("preflight missing")?;
        let line = pf
            .clock_conflict_summaries
            .iter()
            .find(|s| s.contains("Read Aloud"))
            .ok_or("Read Aloud clock summary missing")?;
        assert_ne!(line, "Read Aloud (Clock Window)");
        assert!(line.to_ascii_lowercase().contains("soul"), "got: {line}");
        assert!(line.contains("6.0s"), "got: {line}");
        assert_eq!(
            pf.clock_conflict_details.as_deref(),
            Some(pf.clock_conflict_summaries.as_slice())
        );
    }

    // Subcase 4: read_aloud_window with finite slow soul art (> 6.0s).
    {
        let soul_art_id = g
            .combat_arts
            .iter()
            .find_map(|(_, aid, def)| {
                let is_soul = def
                    .fields
                    .get("soul_pct")
                    .and_then(sim_data::DataVal::as_f64)
                    .unwrap_or(0.0)
                    > 0.0
                    || def
                        .fields
                        .get("soul_part")
                        .and_then(sim_data::DataVal::as_f64)
                        .unwrap_or(0.0)
                        > 0.0
                    || def.tags.iter().any(|t| t.eq_ignore_ascii_case("soul"));
                (is_soul && def.cooldown > 0.0 && !def.fields.contains_key("requires"))
                    .then(|| aid.to_owned())
            })
            .ok_or("no live soul art found")?;

        let mut db = WorldDb::default();
        let mut p = make_base_person(1, "Slow Soul Chant Tester", 2)?;
        p.techniques.insert(
            "t_read_slow".to_owned(),
            PersonTechRecord {
                layer: Some(6),
                def: Some(Arc::new(PersonTechDefRecord {
                    tech_id: "t_read_slow".to_owned(),
                    name: "Slow Chant Manual".to_owned(),
                    tech_kind: "main".to_owned(),
                    passives: Some(vec![
                        json!({"stat": "art_speed_pct", "value": -80.0, "scope": ["art"]}),
                    ]),
                    abilities: vec![ItemAbilityEntry {
                        ability_id: soul_art_id,
                        unlock_layer: 1.0,
                    }],
                    effects: vec![json!("Read Aloud")],
                    ..PersonTechDefRecord::default()
                })),
                ..PersonTechRecord::default()
            },
        );
        p.main_tech = Some("t_read_slow".to_owned());
        db.upsert_person(pid(1), p.clone());
        let session = SessionState {
            player_id: p.id.clone(),
            ..SessionState::default()
        };
        let cv = build_character_detail(Some(&p.id), &session, &db, Some(&g))
            .ok_or("CharacterView missing")?;
        let pf = cv.preflight.as_deref().ok_or("preflight missing")?;
        let line = pf
            .clock_conflict_summaries
            .iter()
            .find(|s| s.contains("Read Aloud"))
            .ok_or("Read Aloud slow summary missing")?;
        assert!(
            line.contains("> 6.0s"),
            "expected finite '> 6.0s', got: {line}"
        );
        assert_eq!(
            pf.clock_conflict_details.as_deref(),
            Some(pf.clock_conflict_summaries.as_slice())
        );
    }
    Ok(())
}

#[test]
fn t012_rc04_item_control_ownership_consign_overflow_array_slots_and_dedup() -> Res {
    let g = gd()?;

    // Subcase 1: Foreign / reserved / consigned / lost / destroyed_year items & side-trees excluded.
    {
        let mut db = WorldDb::default();
        let mut p = make_base_person(1, "Item Gate Tester", 2)?;
        let make_bad_item = |id_num: u32, owner: &str| {
            let mut it = ItemRecord {
                id: iid(id_num).to_string(),
                name: Some(format!("Tainted Seal {id_num}")),
                owner_id: Some(owner.to_owned()),
                kind: Some("artifact".to_owned()),
                base: Some("an".to_owned()),
                grade: Some(1),
                affixes: Some(json!([
                    {"stat": "healing_pct", "value": 25.0},
                    {"stat": "attack_pct", "value": 10.0, "scope": ["fan"]}
                ])),
                ..ItemRecord::default()
            };
            it.extras
                .insert("side_tree_template".to_owned(), json!("item_defence"));
            it
        };
        let mut i_foreign = make_bad_item(101, "p99");
        let mut i_reserved = make_bad_item(102, "p1");
        i_reserved.reserved = Some(true);
        let mut i_consigned = make_bad_item(103, "p1");
        i_consigned.consigned = Some(true);
        let mut i_lost = make_bad_item(104, "p1");
        i_lost.lost = Some(true);
        let mut i_destroyed = make_bad_item(105, "p1");
        i_destroyed
            .extras
            .insert("destroyed_year".to_owned(), json!(12));
        i_foreign.grade = Some(1);

        let mut eq_map = serde_json::Map::new();
        let mut st_map = serde_json::Map::new();
        for (idx, it) in [i_foreign, i_reserved, i_consigned, i_lost, i_destroyed]
            .into_iter()
            .enumerate()
        {
            let id_str = it.id.clone();
            db.upsert_item(iid(101 + idx as u32), it);
            eq_map.insert(format!("slot_{idx}"), json!(id_str));
            st_map.insert(format!("item:{id_str}"), json!({ "mend_2": 2 }));
        }
        p.equipped = Some(Value::Object(eq_map));
        p.side_tree_ranks = Some(Value::Object(st_map));
        db.upsert_person(pid(1), p.clone());
        let session = SessionState {
            player_id: p.id.clone(),
            ..SessionState::default()
        };
        let cv = build_character_detail(Some(&p.id), &session, &db, Some(&g))
            .ok_or("CharacterView missing")?;
        let pf = cv.preflight.as_deref().ok_or("preflight missing")?;
        assert!(!pf.active_art_ids.iter().any(|a| a == "seal-slam"));
        assert!(
            !pf.scoped_matches.iter().any(|m| {
                m.source_id.starts_with("side_tree:item:")
                    || matches!(
                        m.source_id.as_str(),
                        "i101" | "i102" | "i103" | "i104" | "i105"
                    )
            }),
            "inactive items leaked into scoped_matches: {:?}",
            pf.scoped_matches
        );
        assert!(!pf.dead_healing);
        assert_eq!(pf.healing_pct, Some(0.0));
    }

    // Subcase 2: Divine Sense / slot-cap overflow excluded via sheet.cached_control().
    {
        let mut db = WorldDb::default();
        let mut p = make_base_person(1, "Overflow Tester", 0)?;
        if let Some(tp) = p.thien_phu.as_mut() {
            tp.than_hon = 10.0;
        }
        let i_ctrl = ItemRecord {
            id: iid(201).to_string(),
            name: Some("Controlled Sword".to_owned()),
            owner_id: Some(p.id.clone()),
            kind: Some("artifact".to_owned()),
            base: Some("phi_kiem".to_owned()),
            grade: Some(1),
            affixes: Some(json!([{"stat": "attack_pct", "value": 10.0, "scope": ["sword"]}])),
            ..ItemRecord::default()
        };
        let mut i_over = ItemRecord {
            id: iid(202).to_string(),
            name: Some("Overflow Grade-5 Seal".to_owned()),
            owner_id: Some(p.id.clone()),
            kind: Some("artifact".to_owned()),
            base: Some("an".to_owned()),
            grade: Some(5),
            affixes: Some(json!([
                {"stat": "healing_pct", "value": 30.0},
                {"stat": "attack_pct", "value": 10.0, "scope": ["fan"]}
            ])),
            ..ItemRecord::default()
        };
        let mut eq_list = vec![iid(201).to_string()];
        for n in 210..=215 {
            db.upsert_item(
                iid(n),
                ItemRecord {
                    id: iid(n).to_string(),
                    name: Some(format!("Extra Sword {n}")),
                    owner_id: Some(p.id.clone()),
                    kind: Some("artifact".to_owned()),
                    base: Some("phi_kiem".to_owned()),
                    grade: Some(1),
                    ..ItemRecord::default()
                },
            );
            eq_list.push(iid(n).to_string());
        }
        i_over
            .extras
            .insert("side_tree_template".to_owned(), json!("item_defence"));
        db.upsert_item(iid(201), i_ctrl);
        db.upsert_item(iid(202), i_over);
        eq_list.push(iid(202).to_string());
        p.equipped = Some(json!(eq_list));
        p.side_tree_ranks = Some(json!({
            format!("item:{}", iid(202)): { "mend_2": 2 }
        }));
        db.upsert_person(pid(1), p.clone());
        let session = SessionState {
            player_id: p.id.clone(),
            ..SessionState::default()
        };
        let cv = build_character_detail(Some(&p.id), &session, &db, Some(&g))
            .ok_or("CharacterView missing")?;
        let ctrl_row = cv
            .gear
            .iter()
            .find(|g_it| g_it.item_id.as_deref() == Some("i201"))
            .ok_or("i201 missing from gear")?;
        let over_row = cv
            .gear
            .iter()
            .find(|g_it| g_it.item_id.as_deref() == Some("i202"))
            .ok_or("i202 missing from gear")?;
        assert!(ctrl_row.controlled && !over_row.controlled);

        let pf = cv.preflight.as_deref().ok_or("preflight missing")?;
        assert!(pf.scoped_matches.iter().any(|m| m.source_id == "i201"));
        assert!(!pf.active_art_ids.iter().any(|a| a == "seal-slam"));
        assert!(
            !pf.scoped_matches
                .iter()
                .any(|m| m.source_id == "i202" || m.source_id.starts_with("side_tree:item:i202"))
        );
        assert!(!pf.dead_healing);
        assert_eq!(pf.healing_pct, Some(0.0));
    }

    // Subcase 3: Array-valued Object slot (`{"extra": [i_arr]}`).
    {
        let mut db = WorldDb::default();
        let mut p = make_base_person(1, "Array Slot Tester", 2)?;
        let i_arr = ItemRecord {
            id: iid(203).to_string(),
            name: Some("Extra Slot Seal".to_owned()),
            owner_id: Some(p.id.clone()),
            kind: Some("artifact".to_owned()),
            base: Some("an".to_owned()),
            grade: Some(1),
            affixes: Some(json!([{"stat": "healing_pct", "value": 20.0}])),
            ..ItemRecord::default()
        };
        db.upsert_item(iid(203), i_arr);
        p.equipped = Some(json!({ "extra": [iid(203).to_string()] }));
        db.upsert_person(pid(1), p.clone());
        let session = SessionState {
            player_id: p.id.clone(),
            ..SessionState::default()
        };
        let cv = build_character_detail(Some(&p.id), &session, &db, Some(&g))
            .ok_or("CharacterView missing")?;
        let pf = cv.preflight.as_deref().ok_or("preflight missing")?;
        assert!(pf.active_art_ids.iter().any(|a| a == "seal-slam"));
        assert!(pf.dead_healing);
        assert!((pf.healing_pct.unwrap_or(-1.0) - 20.0).abs() < 1e-6);
    }

    // Subcase 4: Cap #6 aliased unhydrated main_tech + tree/way dedup + float unlock_layer: 3.0.
    {
        let mut main_tpls: Vec<(String, String)> = Vec::new();
        for (_, k, tpl) in g.items_cong_phap.templates.iter() {
            if tpl.tech_kind != "main" {
                continue;
            }
            if let Some(aid) = tpl.abilities.iter().find_map(|ab| {
                let id = ab.get("ability_id").and_then(sim_data::DataVal::as_str)?;
                let ul = ab
                    .get("unlock_layer")
                    .and_then(sim_data::DataVal::as_f64)
                    .unwrap_or(1.0);
                let art = g.combat_arts.get_by_key(id)?;
                (ul <= 6.0 && !art.fields.contains_key("requires")).then(|| id.to_owned())
            }) && main_tpls.iter().all(|(_, prev_aid)| prev_aid != &aid)
            {
                main_tpls.push((k.to_owned(), aid));
                if main_tpls.len() == 2 {
                    break;
                }
            }
        }
        if main_tpls.len() < 2 {
            return Err(
                "expected at least two distinct main CongPhap templates with abilities".into(),
            );
        }
        let (tpl_main, art_main) = main_tpls[0].clone();
        let (tpl_second, art_second) = main_tpls[1].clone();

        let mut p = make_base_person(1, "Cap6 Dedup Float Tester", 2)?;
        p.capabilities = Some(json!([6]));
        p.techniques.insert(
            "alias_main".to_owned(),
            PersonTechRecord {
                id: Some(tpl_main),
                layer: Some(6),
                def: None,
                ..PersonTechRecord::default()
            },
        );
        p.main_tech = Some("alias_main".to_owned());
        p.techniques.insert(
            tpl_second.clone(),
            PersonTechRecord {
                id: Some(tpl_second.clone()),
                layer: Some(6),
                def: None,
                ..PersonTechRecord::default()
            },
        );
        p.second_tech = Some(tpl_second);
        p.techniques.insert(
            "t_float_lock".to_owned(),
            PersonTechRecord {
                layer: Some(1),
                def: Some(Arc::new(PersonTechDefRecord {
                    tech_id: "t_float_lock".to_owned(),
                    name: "Locked Keen Edge Manual".to_owned(),
                    tech_kind: "aux".to_owned(),
                    effects: vec![json!({"name": "Keen Edge", "unlock_layer": 3.0})],
                    ..PersonTechDefRecord::default()
                })),
                ..PersonTechRecord::default()
            },
        );
        p.aux_tech = vec!["t_float_lock".to_owned()];
        p.tree_nodes = vec![2042, 2042];
        p.way_nodes_open = Some(json!({ "si": [1, 1] }));

        let rep = analyze_person(&p, &g, None, None);
        assert!(
            rep.active_art_ids.contains(&art_main) && rep.active_art_ids.contains(&art_second),
            "Cap #6 aliased unhydrated main_tech must keep both '{art_main}' and '{art_second}', got {:?}",
            rep.active_art_ids
        );
        assert_eq!(
            rep.scoped_matches
                .iter()
                .filter(|m| m.source_id == "tree:2042")
                .count(),
            1,
            "duplicate tree_nodes must deduplicate"
        );
        assert_eq!(
            rep.scoped_matches
                .iter()
                .filter(|m| m.source_id == "way:si:1")
                .count(),
            1,
            "duplicate way_nodes_open must deduplicate"
        );
        assert!(
            !rep.stat_overrides.contains_key("block_rating"),
            "unlock_layer: 3.0 at layer 1 must NOT unlock Keen Edge"
        );
    }
    Ok(())
}
