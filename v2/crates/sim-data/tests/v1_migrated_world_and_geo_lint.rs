//! Wave 15 v1 Test Migration Cluster `M03` (`sim-data`):
//! Continent Graph, 28 Named Routes, Tile Secrets, 50 Sects & Great Projects Static Lint.
//!
//! Migrates the data/static-graph invariants from 7 historical v1 GdUnit4 suites:
//! - `unit/world/continent_data_test.gd`
//! - `unit/world/world_named_routes_test.gd`
//! - `unit/world/world_tile_secrets_and_evergreen_test.gd`
//! - `unit/world/world_depth_export_test.gd`
//! - `unit/sects/sect_archetypes_and_wonders_test.gd`
//! - `unit/world/great_projects_schema_and_save_test.gd`
//! - `unit/cultivation/progression_edges_config_test.gd`

use std::collections::{BTreeMap, BTreeSet, VecDeque};
use std::path::PathBuf;

use sim_data::{DataVal, FsAssetSource, GameData, L10nOverlayLoader, Locale};

fn real_source() -> FsAssetSource {
    FsAssetSource::new(
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data"),
        None,
    )
}

fn load_gd() -> Result<(FsAssetSource, GameData), String> {
    let src = real_source();
    let gd = GameData::load(&src).map_err(|e| format!("load live GameData: {e}"))?;
    Ok((src, gd))
}

#[test]
fn m03_continent_graph_entities_routes_connectivity_and_element_means() {
    let (_src, gd) = load_gd().expect("load live GameData");
    let meta = &gd.world_map_meta;

    assert_eq!(meta.grid, [540, 360]);
    assert!((meta.km_per_tile - 25.0).abs() < 1e-9);
    assert_eq!(gd.regions.len(), 20);
    assert_eq!(meta.great_sects.len(), 7);
    assert_eq!(meta.minor_sects.len(), 43);
    assert_eq!(gd.sects.len(), 50);
    assert_eq!(gd.places.len(), 1_494);
    assert_eq!(meta.arrays.len(), 7);
    assert_eq!(meta.routes.len(), 670);

    // 4 tier-1 and 3 tier-2 great sects.
    let t1 = meta
        .great_sects
        .iter()
        .filter(|s| s.get("tier").and_then(DataVal::as_i64) == Some(1))
        .count();
    let t2 = meta
        .great_sects
        .iter()
        .filter(|s| s.get("tier").and_then(DataVal::as_i64) == Some(2))
        .count();
    assert_eq!((t1, t2), (4, 3));

    // Place invariants: valid region IDs, grid bounds, authored beast lairs (14) and v2_slot (1,240).
    let region_ids: BTreeSet<u32> = gd.regions.iter().map(|(_, _, r)| r.id).collect();
    let mut place_ids: BTreeSet<u32> = BTreeSet::new();
    let mut settled_ids: BTreeSet<u32> = BTreeSet::new();
    let mut authored_lairs = 0usize;
    let mut v2_slots = 0usize;
    for (_, _, p) in gd.places.iter() {
        assert!(place_ids.insert(p.id), "duplicate place id {}", p.id);
        assert!(
            region_ids.contains(&p.region_id),
            "place {} references missing region {}",
            p.id,
            p.region_id
        );
        assert!(
            p.tile[0] >= 0 && p.tile[0] < 540 && p.tile[1] >= 0 && p.tile[1] < 360,
            "place {} tile {:?} out of 540x360 bounds",
            p.id,
            p.tile
        );
        let is_v2_slot = p
            .extra
            .get("v2_slot")
            .is_some_and(|v| !v.is_null() && v.as_bool() != Some(false));
        if is_v2_slot {
            v2_slots += 1;
        }
        if p.kind == "beast_lair" && !is_v2_slot {
            authored_lairs += 1;
        }
        if matches!(
            p.kind.as_str(),
            "great_seat" | "minor_seat" | "city" | "town" | "village" | "market" | "sect_hall"
        ) {
            settled_ids.insert(p.id);
        }
    }
    assert_eq!(authored_lairs, 14);
    assert_eq!(v2_slots, 1_240);
    for &arr_place in &meta.arrays {
        assert!(
            place_ids.contains(&arr_place),
            "array references missing place {arr_place}"
        );
    }

    // Route invariants: positive tiles/km, cost >= tiles, valid endpoints, 4 kinds, BFS connected.
    let mut adj: BTreeMap<u32, Vec<u32>> = BTreeMap::new();
    let mut kind_counts: BTreeMap<String, usize> = BTreeMap::new();
    for r in &meta.routes {
        let a = r.get("a").and_then(DataVal::as_i64).expect("route.a") as u32;
        let b = r.get("b").and_then(DataVal::as_i64).expect("route.b") as u32;
        assert_ne!(a, b, "self-loop route on {a}");
        assert!(place_ids.contains(&a), "route missing endpoint a={a}");
        assert!(place_ids.contains(&b), "route missing endpoint b={b}");
        let tiles = r.get("tiles").and_then(DataVal::as_f64).expect("tiles");
        let km = r.get("km").and_then(DataVal::as_f64).expect("km");
        let cost = r.get("cost").and_then(DataVal::as_f64).expect("cost");
        assert!(tiles > 0.0 && km > 0.0, "non-positive route {a}-{b}");
        assert!(
            cost + 1e-6 >= tiles,
            "route {a}-{b} cost {cost} < tiles {tiles}"
        );
        let kind = r.get("kind").and_then(DataVal::as_str).expect("kind");
        assert!(
            matches!(kind, "trunk" | "road" | "lane" | "track"),
            "unexpected route kind {kind}"
        );
        *kind_counts.entry(kind.to_owned()).or_default() += 1;
        adj.entry(a).or_default().push(b);
        adj.entry(b).or_default().push(a);
    }
    assert_eq!(kind_counts.len(), 4);

    // BFS across settled places: all 501 settled places connected (0 cut-off after Phase A).
    let start = *settled_ids.iter().next().expect("at least one settled");
    let mut seen: BTreeSet<u32> = BTreeSet::new();
    let mut q: VecDeque<u32> = VecDeque::new();
    seen.insert(start);
    q.push_back(start);
    while let Some(u) = q.pop_front() {
        if let Some(nbrs) = adj.get(&u) {
            for &v in nbrs {
                if seen.insert(v) {
                    q.push_back(v);
                }
            }
        }
    }
    let cutoff: Vec<u32> = settled_ids.difference(&seen).copied().collect();
    assert!(
        cutoff.is_empty(),
        "settled places disconnected from continent road network: {cutoff:?}"
    );

    // Player origin starting homes counts & validity.
    assert_eq!(
        meta.origin_homes.get("tong_mon").map(Vec::len),
        Some(50),
        "tong_mon seats"
    );
    assert_eq!(
        meta.origin_homes.get("tan_tu").map(Vec::len),
        Some(10),
        "tan_tu markets"
    );
    assert_eq!(
        meta.origin_homes.get("gia_toc").map(Vec::len),
        Some(7),
        "gia_toc towns"
    );
    for (origin, homes) in meta.origin_homes.iter() {
        for &pid in homes {
            assert!(
                place_ids.contains(&pid),
                "origin {origin} references missing place {pid}"
            );
        }
    }

    // Five base element means in world_continent.mu sum to 1.0 +/- 1e-6;
    // world_provinces.land_element_means holds positive percentage weights (~100%).
    let base_five = ["moc", "hoa", "tho", "kim", "thuy"];
    let mu_sum: f64 = base_five
        .iter()
        .map(|&e| *meta.mu.get(e).expect("base mu element"))
        .sum();
    assert!(
        (mu_sum - 1.0).abs() <= 1e-6,
        "world_continent.mu five-element sum must be 1.0 +/- 1e-6, got {mu_sum}"
    );
    let prov_mean_sum: f64 = base_five
        .iter()
        .map(|&e| *gd.land_element_means.get(e).expect("land_element_means"))
        .sum();
    assert!(
        (prov_mean_sum - 100.0).abs() <= 0.5,
        "land_element_means five-element percentage sum out of band: {prov_mean_sum}"
    );
}

#[test]
fn m03_28_named_routes_integrity_and_l10n_parity() {
    let (src, gd) = load_gd().expect("load live GameData");
    let mut l10n = L10nOverlayLoader::new();
    let en_recs = l10n
        .load_domain(&src, Locale::En, "world_continent")
        .expect("en world_continent")
        .entries
        .get("records")
        .and_then(DataVal::as_map)
        .expect("en records")
        .clone();
    let vi_recs = l10n
        .load_domain(&src, Locale::Vi, "world_continent")
        .expect("vi world_continent")
        .entries
        .get("records")
        .and_then(DataVal::as_map)
        .expect("vi records")
        .clone();

    let mut ids: BTreeSet<String> = BTreeSet::new();
    let mut names: BTreeSet<String> = BTreeSet::new();
    let mut pairs: BTreeSet<(u32, u32)> = BTreeSet::new();
    let mut by_kind: BTreeMap<String, usize> = BTreeMap::new();
    for r in &gd.world_map_meta.routes {
        let Some(id) = r.get("id").and_then(DataVal::as_str) else {
            continue;
        };
        assert!(ids.insert(id.to_owned()), "duplicate named route id {id}");
        let name = r.get("name").and_then(DataVal::as_str).expect("route name");
        assert!(!name.is_empty());
        assert!(names.insert(name.to_owned()), "duplicate route name {name}");
        let a = r.get("a").and_then(DataVal::as_i64).expect("a") as u32;
        let b = r.get("b").and_then(DataVal::as_i64).expect("b") as u32;
        let pair = if a < b { (a, b) } else { (b, a) };
        assert!(
            pairs.insert(pair),
            "duplicate named route endpoints {pair:?}"
        );
        let kind = r.get("kind").and_then(DataVal::as_str).expect("kind");
        *by_kind.entry(kind.to_owned()).or_default() += 1;

        let key = format!("route.{id}");
        let en_entry = en_recs.get(&key).and_then(DataVal::as_map);
        let vi_entry = vi_recs.get(&key).and_then(DataVal::as_map);
        assert!(en_entry.is_some(), "missing EN overlay for {key}");
        assert!(vi_entry.is_some(), "missing VI overlay for {key}");
        let en_lore = en_entry
            .and_then(|m| m.get("lore"))
            .and_then(DataVal::as_str)
            .unwrap_or("");
        let vi_lore = vi_entry
            .and_then(|m| m.get("lore"))
            .and_then(DataVal::as_str)
            .unwrap_or("");
        assert!(!en_lore.is_empty(), "empty EN lore for {key}");
        assert!(!vi_lore.is_empty(), "empty VI lore for {key}");
        assert_ne!(en_lore, vi_lore, "untranslated VI lore for {key}");
    }

    assert_eq!(ids.len(), 28);
    assert_eq!(by_kind.get("trunk").copied(), Some(14));
    assert_eq!(by_kind.get("road").copied(), Some(8));
    assert_eq!(by_kind.get("lane").copied(), Some(6));
}

#[test]
fn m03_tile_secrets_hidden_slots_kin_ties_and_depth_export_integrity() {
    let (src, gd) = load_gd().expect("load live GameData");
    let wh = &gd.world_history;
    assert_eq!(wh.tile_secrets.len(), 80);
    assert_eq!(wh.legacy_tile_secrets.len(), 14);
    assert_eq!(wh.hidden_slots.len(), 28);

    let region_ids: BTreeSet<u32> = gd.regions.iter().map(|(_, _, r)| r.id).collect();
    let active_slots: BTreeSet<String> = wh
        .tile_secrets
        .iter()
        .map(|(_, _, s)| s.slot.clone())
        .collect();
    let legacy_slots: BTreeSet<String> = wh.legacy_tile_secrets.keys().cloned().collect();
    assert!(
        active_slots.is_disjoint(&legacy_slots),
        "tile_secrets and legacy_tile_secrets slots must not overlap"
    );

    // HEAD anchor slots preserved.
    for (slot, expected_kind) in [
        ("S1-2", "rare herb patch"),
        ("S1-4", "hidden spring"),
        ("S2-4", "pocket vein"),
    ] {
        let sec = wh
            .tile_secrets
            .get_by_key(slot)
            .unwrap_or_else(|| panic!("missing active tile_secret {slot}"));
        assert_eq!(sec.kind, expected_kind);
    }

    let mut l10n = L10nOverlayLoader::new();
    let en_wh = l10n
        .load_domain(&src, Locale::En, "world_history")
        .expect("en world_history")
        .entries
        .get("records")
        .and_then(DataVal::as_map)
        .expect("en wh records")
        .clone();
    let vi_wh = l10n
        .load_domain(&src, Locale::Vi, "world_history")
        .expect("vi world_history")
        .entries
        .get("records")
        .and_then(DataVal::as_map)
        .expect("vi wh records")
        .clone();

    let mut unique_names: BTreeSet<String> = BTreeSet::new();
    for (_, _, s) in wh.tile_secrets.iter() {
        assert!(!s.name.is_empty(), "empty tile_secret name {}", s.slot);
        assert!(
            unique_names.insert(s.name.clone()),
            "duplicate tile_secret name {}",
            s.name
        );
        assert!(
            region_ids.contains(&s.region),
            "tile_secret {} bad region {}",
            s.slot,
            s.region
        );
        assert!(
            !s.candidates.is_empty(),
            "tile_secret {} has no candidates",
            s.slot
        );
        for &[x, y] in &s.candidates {
            assert!(
                (0..540).contains(&x) && (0..360).contains(&y),
                "tile_secret {} OOB candidate [{x},{y}]",
                s.slot
            );
        }
        let ov_key = format!("tile_secret.{}", s.slot);
        let en_lore = en_wh
            .get(&ov_key)
            .and_then(DataVal::as_map)
            .and_then(|m| m.get("lore"))
            .and_then(DataVal::as_str)
            .unwrap_or("");
        let vi_lore = vi_wh
            .get(&ov_key)
            .and_then(DataVal::as_map)
            .and_then(|m| m.get("lore"))
            .and_then(DataVal::as_str)
            .unwrap_or("");
        assert!(!en_lore.is_empty(), "missing EN lore for {ov_key}");
        assert!(!vi_lore.is_empty(), "missing VI lore for {ov_key}");
        assert_ne!(en_lore, vi_lore, "untranslated VI lore for {ov_key}");
    }

    // Kin tie check: khuc_lao_dieu -> khuc_tich_ba must be grandparent_of.
    let khuc_tie = wh
        .ties
        .iter()
        .find(|t| t.a == "khuc_lao_dieu" && t.b == "khuc_tich_ba")
        .expect("khuc_lao_dieu -> khuc_tich_ba tie");
    assert_eq!(khuc_tie.kind, "kin");
    assert_eq!(khuc_tie.relation, "grandparent_of");

    // Depth export anchor cast & beast references + valid sect/place/technique IDs.
    assert!(gd.sects.get_by_key("bang_tam").is_some());
    assert!(wh.people.get_by_key("so_ngoc_ho").is_some());
    assert!(wh.people.get_by_key("lam_tuyet_dieu").is_some());
    assert!(wh.beasts.get_by_key("ngoc_dieu").is_some());

    let valid_sects: BTreeSet<&str> = gd
        .sects
        .iter()
        .map(|(_, k, _)| k)
        .chain(wh.fallen_sects.iter().map(|(_, k, _)| k))
        .collect();
    let valid_places: BTreeSet<u32> = gd.places.iter().map(|(_, _, p)| p.id).collect();
    let valid_cp: BTreeSet<&str> = gd
        .items_cong_phap
        .templates
        .iter()
        .map(|(_, k, _)| k)
        .collect();

    for (_, key, person) in wh.people.iter() {
        if !person.sect.is_empty() && person.sect != "none" && person.sect != "tan_tu" {
            assert!(
                valid_sects.contains(person.sect.as_str()),
                "person {key} references unknown sect '{}'",
                person.sect
            );
        }
        if let Some(home) = person.home {
            assert!(
                valid_places.contains(&home),
                "person {key} references unknown home place {home}"
            );
        }
    }
    for (bkey, build) in wh.cast_builds.iter() {
        assert!(
            wh.people.get_by_key(bkey).is_some(),
            "cast_build {bkey} missing from world_history.people"
        );
        if let Some(main_cp) = build.fields.get("main").and_then(DataVal::as_str)
            && !main_cp.is_empty()
        {
            assert!(
                valid_cp.contains(main_cp),
                "cast_build {bkey} references unknown main cong_phap '{main_cp}'"
            );
        }
    }
}

#[test]
fn m03_50_sects_teaching_archetypes_leader_titles_and_great_projects() {
    let (_src, gd) = load_gd().expect("load live GameData");

    // Sects members: 15 suffix titles covering all 50 sects, 10 archetype dial presets, 10 ranks.
    let sm = &gd.sects_members;
    let suffix_map = sm
        .config
        .get("leader_title_by_suffix")
        .and_then(DataVal::as_map)
        .expect("leader_title_by_suffix map");
    assert_eq!(suffix_map.len(), 15);
    assert_eq!(sm.archetype_dials.len(), 10);
    for (arch, dials) in sm.archetype_dials.iter() {
        for (dial, &val) in dials.iter() {
            assert!(
                (0..=4).contains(&val),
                "archetype {arch} dial {dial} out of 0..=4: {val}"
            );
        }
    }
    assert_eq!(sm.rank_names.len(), 10);
    assert_eq!(sm.sect_archetypes.len(), 50);

    let suffixes: Vec<&str> = suffix_map.keys().map(String::as_str).collect();
    let valid_cp: BTreeSet<&str> = gd
        .items_cong_phap
        .templates
        .iter()
        .map(|(_, k, _)| k)
        .collect();
    assert_eq!(gd.sects_teaching.cong_phap.len(), 50);

    for (_, skey, sect) in gd.sects.iter() {
        assert!(
            sm.sect_archetypes.contains_key(skey),
            "sect {skey} missing from sect_archetypes"
        );
        let matched_suffix = suffixes.iter().any(|sfx| sect.name.ends_with(sfx));
        assert!(
            matched_suffix,
            "sect {skey} ('{}') matches no leader_title_by_suffix entry",
            sect.name
        );
        let pool = gd
            .sects_teaching
            .cong_phap
            .get(skey)
            .unwrap_or_else(|| panic!("sect {skey} missing from sects_teaching.cong_phap"));
        assert!(
            (1..=3).contains(&pool.len()),
            "sect {skey} cong_phap pool size {} outside 1..=3",
            pool.len()
        );
        for entry in pool {
            let cid = entry
                .as_str()
                .or_else(|| entry.get("id").and_then(DataVal::as_str))
                .expect("cong_phap id");
            assert!(
                valid_cp.contains(cid),
                "sect {skey} teaches unknown cong_phap '{cid}'"
            );
        }
    }

    // Great Projects: 10 canonical kinds with exact stage counts, 4 Upkept / 6 Permanent,
    // F1-F6 constants, zero 'miasma' token, 12 starting projects covering all 7 Great Sects.
    let gp = &gd.great_projects;
    assert_eq!(gp.kind_order.len(), 10);
    assert_eq!(gp.kinds.len(), 10);
    let expected_stages: [(&str, usize, bool); 10] = [
        ("tu_linh_dai_tran", 5, true),
        ("linh_mach_cu", 3, false),
        ("linh_dien", 3, false),
        ("thien_the", 4, false),
        ("thuong_hoi_quan", 4, true),
        ("hai_de", 4, false),
        ("ho_thanh_dai_tran", 4, true),
        ("tang_kinh_cac", 3, false),
        ("dan_lo", 3, true),
        ("tinh_that", 2, false),
    ];
    let mut upkept_count = 0usize;
    let mut perm_count = 0usize;
    for (idx, &(k, stages, is_upkept)) in expected_stages.iter().enumerate() {
        assert_eq!(gp.kind_order[idx], k);
        let def = gp.kinds.get_by_key(k).expect("gp kind");
        assert_eq!(def.stages.len(), stages, "stage count for {k}");
        assert_eq!(
            def.fields.get("upkept").and_then(DataVal::as_bool),
            Some(is_upkept),
            "upkept flag for {k}"
        );
        if is_upkept {
            upkept_count += 1;
        } else {
            perm_count += 1;
        }
        let joined = format!("{} {} {} {}", def.name, def.name_en, def.desc, def.desc_en);
        assert!(
            !joined.to_ascii_lowercase().contains("miasma"),
            "retired 'miasma' token leaked in great project kind {k}"
        );
    }
    assert_eq!((upkept_count, perm_count), (4, 6));

    for key in [
        "g_stage",
        "g_refine",
        "track_surcharge",
        "u_gp",
        "ruin_seasons",
        "gp_invest_share",
        "patron_threshold_frac",
        "bm_floor",
    ] {
        assert!(
            gp.constants.contains_key(key),
            "great_projects.constants missing {key}"
        );
    }

    assert_eq!(gp.starting_projects.len(), 12);
    let valid_places: BTreeSet<u32> = gd.places.iter().map(|(_, _, p)| p.id).collect();
    let mut covered_great_sects: BTreeSet<String> = BTreeSet::new();
    for sp in &gp.starting_projects {
        assert!(
            valid_places.contains(&sp.continent_id),
            "starting project {} references missing place {}",
            sp.kind,
            sp.continent_id
        );
        assert!(gp.kinds.get_by_key(&sp.kind).is_some());
        assert!(!sp.custom_name_en.is_empty() && !sp.custom_name_vi.is_empty());
        assert!(!sp.lore_en.is_empty() && !sp.lore_vi.is_empty());
        assert!(!sp.lore_en.to_ascii_lowercase().contains("miasma"));
        if gd
            .world_map_meta
            .great_sect_keys
            .contains(&sp.founder_sect_key)
        {
            covered_great_sects.insert(sp.founder_sect_key.clone());
        }
    }
    assert_eq!(
        covered_great_sects.len(),
        7,
        "starting_projects must cover all 7 Great Sects"
    );
    assert!(!gp.place_overrides.is_empty());
}

#[test]
fn m03_progression_edges_and_co_duyen_guardrails() {
    let (_src, gd) = load_gd().expect("load live GameData");
    let ce = &gd.character_edges.sections;

    let perks = ce.get("perks").and_then(DataVal::as_list).expect("perks");
    assert_eq!(perks.len(), 8);

    let player = ce.get("player").and_then(DataVal::as_map).expect("player");
    let per_realm: Vec<i64> = player
        .get("co_duyen_per_realm")
        .and_then(DataVal::as_list)
        .expect("co_duyen_per_realm")
        .iter()
        .map(|v| v.as_i64().expect("int"))
        .collect();
    assert_eq!(per_realm, vec![3, 3, 2, 2]);

    // Dead NPC keys removed; gate_steps & rich_family locked verbatim.
    let npc = ce.get("npc").and_then(DataVal::as_map).expect("npc");
    for dead in ["npc_perks", "npc_co_duyen", "prodigy_roll"] {
        assert!(
            !npc.contains_key(dead),
            "retired dead key '{dead}' reappeared in character_edges.npc"
        );
    }
    let gate_steps = npc
        .get("gate_steps")
        .and_then(DataVal::as_list)
        .expect("gate_steps");
    assert_eq!(gate_steps.len(), 4);
    let expected_bases = [0.123, 0.078, 0.059, 0.032];
    for (step, exp_base) in gate_steps.iter().zip(expected_bases) {
        let actual = step.get("base").and_then(DataVal::as_f64).expect("base");
        assert!((actual - exp_base).abs() < 1e-9);
    }

    // Cap #6/#22/#23 have npc_effect.type == "p_step_add".
    for cap_id in ["6", "22", "23"] {
        let cap = gd
            .dao_do_capabilities
            .get_by_key(cap_id)
            .unwrap_or_else(|| panic!("missing cap {cap_id}"));
        assert_eq!(
            cap.npc_effect.get("type").and_then(DataVal::as_str),
            Some("p_step_add"),
            "cap {cap_id} must use npc_effect.type == p_step_add"
        );
    }

    // events_budgets.co_duyen_effects exact list.
    let cd_effects = gd
        .events_budgets
        .allowed_lists
        .get("co_duyen_effects")
        .expect("co_duyen_effects");
    assert_eq!(
        cd_effects,
        &vec![
            "breakthrough_pill".to_owned(),
            "plan_herb".to_owned(),
            "talisman:pha_canh".to_owned(),
        ]
    );
}
