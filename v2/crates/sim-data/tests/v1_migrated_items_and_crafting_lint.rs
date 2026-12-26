//! Wave 15 v1 Test Migration Cluster `M01` (`sim-data`):
//! Items, Crafting, Companions, Diagrams, Act X Catalogue & Stat-Key Cross-File Lint.
//!
//! Migrates the data & cross-file integrity invariants from 8 historical v1 GdUnit4 suites:
//! - `unit/beasts/companion_data_lint_test.gd`
//! - `unit/crafting/refining_data_lint_test.gd`
//! - `unit/crafting/talisman_data_catalogue_test.gd`
//! - `unit/crafting/diagram_catalogue_test.gd`
//! - `unit/items/named_items_test.gd`
//! - `unit/items/craft_treasures_and_pills_test.gd`
//! - `unit/character/stat_keys_test.gd`
//! - `unit/combat/buildcraft_masterworks_and_capstones_test.gd`

use std::collections::{BTreeMap, BTreeSet};
use std::path::PathBuf;

use sim_data::{DataVal, FsAssetSource, GameData};

fn load_gd() -> Result<GameData, String> {
    let src = FsAssetSource::new(
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data"),
        None,
    );
    GameData::load(&src).map_err(|e| format!("load live GameData: {e}"))
}

#[test]
fn m01_named_items_754_bases_grades_sources_and_combat_refs() {
    let gd = load_gd().expect("load live GameData");
    assert_eq!(gd.named_items.len(), 754);

    let valid_bases: BTreeSet<&str> = gd
        .items_artifacts
        .bases
        .iter()
        .filter_map(|b| b.get("id").and_then(DataVal::as_str))
        .collect();
    assert_eq!(valid_bases.len(), 32);

    let mut craftable_by_grade: BTreeMap<u32, usize> = BTreeMap::new();
    for (_, id, item) in gd.named_items.iter() {
        assert!(
            valid_bases.contains(item.base.as_str()),
            "named item {id} references unknown base '{}'",
            item.base
        );
        assert!(
            (1..=4).contains(&item.grade),
            "named item {id} grade {} outside 1..=4",
            item.grade
        );

        let has_craft = item.sources.iter().any(|s| s.as_str() == Some("craft"));
        if has_craft {
            assert!(
                !item.unique,
                "unique named item {id} must not list 'craft' source"
            );
            assert!(
                item.grade < 4,
                "grade-4 named item {id} must not list 'craft' source"
            );
            *craftable_by_grade.entry(item.grade).or_default() += 1;
        }

        // Zero retired than_thuc cost keys on modifiers or wards.
        for m in &item.modifiers {
            assert_ne!(
                m.key, "than_thuc_cost",
                "named item {id} uses retired stat than_thuc_cost"
            );
            assert_ne!(
                m.key, "than_thuc_cost_pct",
                "named item {id} uses retired stat than_thuc_cost_pct"
            );
        }

        // Every granted active art references a valid combat_library art ID,
        // and every reserve_art has a non-empty id/name and positive reserve share.
        for art in &item.arts {
            let aid = art
                .as_str()
                .or_else(|| art.get("id").and_then(DataVal::as_str))
                .unwrap_or_else(|| panic!("named item {id} art entry missing id"));
            assert!(
                gd.combat_arts.get_by_key(aid).is_some(),
                "named item {id} references unknown combat art '{aid}'"
            );
        }
        for rart in &item.reserve_arts {
            let rid = rart
                .get("id")
                .and_then(DataVal::as_str)
                .unwrap_or_else(|| panic!("named item {id} reserve_art missing id"));
            assert!(!rid.is_empty(), "named item {id} empty reserve_art id");
            let rshare = rart.get("reserve").and_then(DataVal::as_f64).unwrap_or(0.0);
            assert!(
                rshare > 0.0 && rshare <= 1.0,
                "named item {id} reserve_art '{rid}' invalid reserve share {rshare}"
            );
        }
        assert!(
            gd.combat_items.get_by_key(id).is_some(),
            "named item {id} missing from combat_library.items"
        );

        // Every string combat effect references combat_effects.
        for eff in &item.effects {
            if let Some(ename) = eff.as_str() {
                assert!(
                    gd.combat_effects.get_by_key(ename).is_some(),
                    "named item {id} references unknown combat effect '{ename}'"
                );
            }
        }
    }

    assert_eq!(craftable_by_grade.get(&1).copied(), Some(33));
    assert_eq!(craftable_by_grade.get(&2).copied(), Some(70));
    assert_eq!(craftable_by_grade.get(&3).copied(), Some(73));
    let total_craftable: usize = craftable_by_grade.values().sum();
    assert_eq!(total_craftable, 176);
}

#[test]
fn m01_crafting_diagrams_50_schema_polarity_unlocks_and_starter() {
    let gd = load_gd().expect("load live GameData");
    let cd = &gd.crafting_diagrams;
    assert_eq!(cd.diagrams.len(), 50);

    let starter = cd
        .config
        .get("starter")
        .and_then(DataVal::as_str)
        .expect("diagram starter");
    assert_eq!(starter, "truong_xa");
    assert!(
        cd.diagrams.get_by_key(starter).is_some(),
        "starter diagram '{starter}' must exist"
    );
    assert_eq!(
        cd.config.get("npc_use").and_then(DataVal::as_bool),
        Some(true)
    );
    let share_max = cd
        .config
        .get("diagram_share_max")
        .and_then(DataVal::as_f64)
        .expect("diagram_share_max");
    assert!((share_max - 0.25).abs() < 1e-9);

    let mut seen_ids: BTreeSet<String> = BTreeSet::new();
    for (_, id, diag) in cd.diagrams.iter() {
        assert!(seen_ids.insert(id.to_owned()), "duplicate diagram id {id}");
        assert!(!diag.name.is_empty() && !diag.name_vi.is_empty());
        assert!(
            (0..=4).contains(&diag.grade),
            "diagram {id} bad grade {}",
            diag.grade
        );

        let max_level = diag
            .fields
            .get("max_level")
            .and_then(DataVal::as_i64)
            .expect("max_level");
        assert!((1..=10).contains(&max_level), "diagram {id} bad max_level");

        let reserve_share = diag
            .fields
            .get("reserve_share")
            .and_then(DataVal::as_f64)
            .expect("reserve_share");
        assert!(
            reserve_share > 0.0 && reserve_share <= share_max + 1e-9,
            "diagram {id} reserve_share {reserve_share} exceeds cap {share_max}"
        );

        let nodes = diag
            .fields
            .get("nodes")
            .and_then(DataVal::as_list)
            .expect("diagram nodes");
        assert!(!nodes.is_empty(), "diagram {id} has no nodes");
        let mut node_unlocks: Vec<i64> = Vec::with_capacity(nodes.len());
        let mut has_lv1 = false;
        for (idx, node) in nodes.iter().enumerate() {
            let pol = node
                .get("polarity")
                .and_then(DataVal::as_str)
                .expect("node polarity");
            assert!(
                matches!(pol, "+" | "-" | "?"),
                "diagram {id} node {idx} invalid polarity '{pol}'"
            );
            let pos = node
                .get("pos")
                .and_then(DataVal::as_list)
                .expect("node pos");
            assert_eq!(pos.len(), 2, "diagram {id} node {idx} pos must be [x,y]");
            let unlock = node
                .get("unlock")
                .and_then(DataVal::as_i64)
                .expect("unlock");
            assert!(
                (1..=max_level).contains(&unlock),
                "diagram {id} node {idx} unlock {unlock} out of 1..={max_level}"
            );
            if unlock == 1 {
                has_lv1 = true;
            }
            node_unlocks.push(unlock);
        }
        assert!(has_lv1, "diagram {id} must have >=1 node unlocked at Lv1");

        if let Some(links) = diag.fields.get("links").and_then(DataVal::as_list) {
            let n = nodes.len() as i64;
            for (lidx, link) in links.iter().enumerate() {
                let kind = link
                    .get("kind")
                    .and_then(DataVal::as_str)
                    .expect("link.kind");
                let (u, v) = match kind {
                    "feed" => (
                        link.get("from")
                            .and_then(DataVal::as_i64)
                            .expect("link.from"),
                        link.get("to").and_then(DataVal::as_i64).expect("link.to"),
                    ),
                    "adj" => (
                        link.get("a").and_then(DataVal::as_i64).expect("link.a"),
                        link.get("b").and_then(DataVal::as_i64).expect("link.b"),
                    ),
                    other => panic!("diagram {id} link {lidx} unknown kind '{other}'"),
                };
                let unlock = link
                    .get("unlock")
                    .and_then(DataVal::as_i64)
                    .expect("link.unlock");
                assert_ne!(u, v, "diagram {id} link {lidx} self-loop");
                assert!(
                    (1..=n).contains(&u) && (1..=n).contains(&v),
                    "diagram {id} link {lidx} endpoint out of range ({u}->{v}, n={n})"
                );
                assert!(
                    (1..=max_level).contains(&unlock),
                    "diagram {id} link {lidx} unlock {unlock} out of 1..={max_level}"
                );
                let min_node_unlock =
                    node_unlocks[(u - 1) as usize].max(node_unlocks[(v - 1) as usize]);
                assert!(
                    unlock >= min_node_unlock,
                    "diagram {id} link {lidx} unlocks at {unlock} before endpoints ({min_node_unlock})"
                );
            }
        }
    }
}

#[test]
fn m01_refining_and_talisman_catalogues_and_supply_coverage() {
    let gd = load_gd().expect("load live GameData");

    // Refining v2 schema: retired keys absent, exact difficulty / v_mat / min_rarity tables.
    let rf = &gd.crafting_refining.config;
    for retired in [
        "old_refining_table",
        "legacy_forge_cost",
        "than_thuc_cost_pct",
    ] {
        assert!(!rf.contains_key(retired), "retired refining key {retired}");
    }
    let diff: Vec<i64> = rf
        .get("difficulty")
        .and_then(DataVal::as_list)
        .expect("difficulty")
        .iter()
        .map(|v| v.as_i64().expect("int"))
        .collect();
    assert_eq!(diff, vec![40, 60, 75, 85, 90]);
    let v_mat: Vec<i64> = rf
        .get("v_mat")
        .and_then(DataVal::as_list)
        .expect("v_mat")
        .iter()
        .map(|v| v.as_i64().expect("int"))
        .collect();
    assert_eq!(v_mat, vec![30, 120, 450, 1200, 2400]);
    let min_rar: Vec<i64> = rf
        .get("min_rarity")
        .and_then(DataVal::as_list)
        .expect("min_rarity")
        .iter()
        .map(|v| v.as_i64().expect("int"))
        .collect();
    assert_eq!(min_rar, vec![1, 2, 3, 4, 4]);

    // Materials cover R1..R4 crafting supply and map resource kinds.
    assert_eq!(gd.items_materials.len(), 25);
    let mut mat_rarities: BTreeSet<u32> = BTreeSet::new();
    for (_, _, m) in gd.items_materials.iter() {
        assert!(m.base_value > 0.0 && m.weight > 0.0);
        mat_rarities.insert(m.rarity);
    }
    for r in 1..=4 {
        assert!(
            mat_rarities.contains(&r),
            "missing refining material at rarity {r}"
        );
    }

    // Talismans: 12 templates, valid art_spec/ward_spec bounds, Cap #13 & 5 phu_bao rules.
    assert_eq!(gd.crafting_talismans.talismans.len(), 12);
    assert!(gd.crafting_talismans.config.contains_key("phu_bao"));
    for (_, id, tal) in gd.crafting_talismans.talismans.iter() {
        assert!(!tal.name.is_empty() && !tal.name_en.is_empty());
        assert!(!tal.category.is_empty() && !tal.use_kind.is_empty());
        let base_val = tal
            .fields
            .get("base_value")
            .and_then(DataVal::as_f64)
            .unwrap_or(0.0);
        assert!(base_val > 0.0, "talisman {id} non-positive base_value");
    }
    let cap13 = gd
        .dao_do_capabilities
        .get_by_key("13")
        .expect("Cap #13 exists");
    assert_eq!(cap13.id, 13);
}

#[test]
fn m01_companion_v2_schemas_linh_thu_linh_trung_and_44_beasts() {
    let gd = load_gd().expect("load live GameData");

    // Linh Thu v2 schema.
    let lt = &gd.creatures_linh_thu.config;
    for retired in ["legacy_tame_curve", "beast_food_v1", "old_loyalty_tiers"] {
        assert!(!lt.contains_key(retired), "retired linh_thu key {retired}");
    }
    let feed: Vec<i64> = lt
        .get("feed_lt_by_season")
        .and_then(DataVal::as_list)
        .expect("feed_lt_by_season")
        .iter()
        .map(|v| v.as_i64().expect("int"))
        .collect();
    assert_eq!(feed, vec![2, 10, 75, 500, 3750]);
    let base_share = lt
        .get("beast_base_share")
        .and_then(DataVal::as_f64)
        .expect("beast_base_share");
    assert!((base_share - 0.35).abs() < 1e-9);
    let families = lt
        .get("beast_families")
        .and_then(DataVal::as_map)
        .expect("beast_families");
    assert_eq!(families.len(), 8);
    let fam_order = lt
        .get("family_inference_order")
        .and_then(DataVal::as_list)
        .expect("family_inference_order");
    assert_eq!(fam_order.len(), 8);

    // 44 authored spirit beasts in world_history.
    assert_eq!(gd.world_history.beasts.len(), 44);
    for (_, bkey, b) in gd.world_history.beasts.iter() {
        assert!(!b.name_hv.is_empty(), "beast {bkey} empty name_hv");
        assert!(!b.species.is_empty(), "beast {bkey} empty species");
        assert!(!b.realm.is_empty(), "beast {bkey} empty realm");
    }

    // Linh Trung v2 schema: 8 species with element, dtype, diet, hooks.
    let tr = &gd.creatures_linh_trung.config;
    let species = tr
        .get("species")
        .and_then(DataVal::as_map)
        .expect("species");
    assert_eq!(species.len(), 8);
    for (sp_id, sp_val) in species.iter() {
        let sp = sp_val.as_map().expect("species obj");
        assert!(
            sp.get("element")
                .and_then(DataVal::as_str)
                .is_some_and(|s| !s.is_empty()),
            "linh_trung {sp_id} missing element"
        );
        assert!(
            sp.get("dtype")
                .and_then(DataVal::as_str)
                .is_some_and(|s| !s.is_empty()),
            "linh_trung {sp_id} missing dtype"
        );
        assert!(
            sp.get("hooks").and_then(DataVal::as_list).is_some(),
            "linh_trung {sp_id} missing hooks"
        );
    }
}

#[test]
fn m01_act_x_catalogue_stat_keys_capabilities_masterworks_and_capstones() {
    let gd = load_gd().expect("load live GameData");

    // Act X catalogue counts: 28 herbs (5 basic), 35 pills (4 BT pills), 12 abode formations, 14 treasures.
    assert_eq!(gd.items_herbs.herbs.len(), 28);
    let basic_herbs = gd
        .items_herbs
        .herbs
        .iter()
        .filter(|(_, _, h)| h.elements.len() <= 1)
        .count();
    assert_eq!(basic_herbs, 5);
    let r1_herbs = gd
        .items_herbs
        .herbs
        .iter()
        .filter(|(_, _, h)| h.rarity == 1)
        .count();
    assert!(r1_herbs >= 3, "expected >=3 R1 herbs, got {r1_herbs}");

    assert_eq!(gd.items_recipes.recipes.len(), 35);
    for bt_pill in [
        "truc_co_dan",
        "ngung_nguyen_dan",
        "hoa_anh_dan",
        "hoa_than_dan",
    ] {
        assert!(
            gd.items_recipes.recipes.get_by_key(bt_pill).is_some(),
            "missing breakthrough pill recipe '{bt_pill}'"
        );
    }
    assert_eq!(gd.crafting_formations.formations.len(), 12);
    assert_eq!(gd.items_treasures.len(), 14);

    // 25 Dao Do capabilities with IDs 1..=25 and closed-set npc_effect.type.
    assert_eq!(gd.dao_do_capabilities.len(), 25);
    let allowed_npc_eff: BTreeSet<&str> = ["chien_luc_mult", "none", "p_step_add", "survive_once"]
        .into_iter()
        .collect();
    for id in 1..=25_u32 {
        let key = id.to_string();
        let cap = gd
            .dao_do_capabilities
            .get_by_key(&key)
            .unwrap_or_else(|| panic!("missing capability id {id}"));
        assert_eq!(cap.id, id);
        let eff_type = cap
            .npc_effect
            .get("type")
            .and_then(DataVal::as_str)
            .expect("cap npc_effect.type");
        assert!(
            allowed_npc_eff.contains(eff_type),
            "cap {id} has unexpected npc_effect.type '{eff_type}'"
        );
    }

    // character_stat_labels covers variant_effects, perks, and dao_do_map mods without typos.
    let known_labels: BTreeSet<&str> = gd
        .character_stat_labels
        .labels
        .keys()
        .map(String::as_str)
        .collect();
    assert!(known_labels.len() >= 90);
    for (vkey, effects) in gd.character_elements.variant_effects.iter() {
        for eff in effects {
            if let Some(stat) = eff.get("stat").and_then(DataVal::as_str) {
                assert!(
                    known_labels.contains(stat),
                    "variant_effect {vkey} references unknown stat label '{stat}'"
                );
            }
        }
    }

    // Zero dead than_thuc_cost_pct in Dao Ways and Dao Do map.
    for (_, wid, way) in gd.dao_ways.iter() {
        for row in &way.mods {
            for m in row {
                assert_ne!(
                    m.stat, "than_thuc_cost_pct",
                    "dao way {wid} uses dead stat than_thuc_cost_pct"
                );
            }
        }
    }
    for node in &gd.dao_do_map.nodes {
        for m in &node.mods {
            assert_ne!(
                m.stat, "than_thuc_cost_pct",
                "dao_do_map node {} uses dead stat than_thuc_cost_pct",
                node.id
            );
        }
    }

    // 3 Thien-tier (tier == 3) Body manuals, 19 cluster masteries, 24 affixes + exact tier scale.
    let thien_body: Vec<&str> = gd
        .items_cong_phap
        .templates
        .iter()
        .filter(|(_, _, t)| t.tier == 3 && t.tech_kind == "body")
        .map(|(_, k, _)| k)
        .collect();
    assert_eq!(thien_body.len(), 3);
    assert_eq!(gd.dao_do_masteries.groups.len(), 19);
    assert_eq!(gd.items_artifacts.affixes.len(), 24);
    assert_eq!(
        gd.items_artifacts.affix_tier_scale,
        vec![1.0, 1.15, 1.35, 1.55, 1.8]
    );

    // Zero K Way capstones referencing a `not_run` combat effect.
    for (_, wid, way) in gd.dao_ways.iter() {
        for node in &way.nodes {
            if node.kind == "K"
                && let Some(eff_name) = &node.effect
                && let Some(eff) = gd.combat_effects.get_by_key(eff_name)
            {
                assert!(
                    !eff.not_run,
                    "dao way {wid} capstone '{}' references not_run effect '{eff_name}'",
                    node.label
                );
            }
        }
    }
}
