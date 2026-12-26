//! Wave 13 Sub-Lane 3B regression tests — `rating_bg_compile` ephemeral key & `build_gen` preflight
//! (`RC6-03-P2-38`, `RC6-03-P3-14`).

use std::num::NonZeroU32;

use serde_json::json;
use sim_core::{ItemId, OrdMap, PersonId};
use sim_data::{ItemRecord, PersonDiagramRecord, PersonRecord};
use sim_state::WorldDb;
use sim_world::build_gen::preflight::{
    ArtTagGrantRule, PreflightArt, PreflightInput, analyze as analyze_preflight,
};
use sim_world::rating_bg_compile::{
    build_ephemeral_key, build_ephemeral_key_at_season, build_ephemeral_key_with_db,
};

fn upsert_art(db: &mut WorldDb, id: u32, owner: PersonId) -> ItemId {
    assert!(id > 0);
    let iid = ItemId::new(NonZeroU32::new(id).unwrap_or(NonZeroU32::MIN));
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            kind: Some("artifact".to_owned()),
            owner_id: Some(owner.to_string()),
            ..ItemRecord::default()
        },
    );
    iid
}

#[test]
fn p2_38_ephemeral_key_hashes_way_nodes_avatar_foreseen_caps_obj_equipped_natal_eff() {
    let mut db = WorldDb::new();
    let mut clk = OrdMap::new();
    clk.insert("year".to_owned(), json!(1200));
    clk.insert("season".to_owned(), json!(4800));
    clk.insert("season_i".to_owned(), json!(0));
    db.world.w_clock = Some(clk);

    let pid = PersonId::from_u32(1).expect("p1");
    let iid = upsert_art(&mut db, 501, pid);
    db.items.get_mut(iid).expect("i501").attack = Some(25.0);
    let diag = |id: &str, lv: i64| PersonDiagramRecord {
        id: id.to_owned(),
        level: lv,
        lay: true,
        ..PersonDiagramRecord::default()
    };
    let base_p = PersonRecord {
        id: pid.to_string(),
        alive: true,
        is_player: true,
        realm_index: 2,
        equipped: Some(json!({"weapon": iid.to_string()})),
        capabilities: Some(json!([7])),
        way_nodes_open: Some(json!({"am": [0, 1]})),
        avatar_way_id: Some("am".to_owned()),
        diagram_preset_foreseen: Some(diag("luong_nghi", 1)),
        natal_item_id: Some(iid.to_string()),
        natal_base_seasons: Some(10),
        natal_anchor_season: Some(4800),
        natal_paused: Some(false),
        ..PersonRecord::default()
    };
    let k_base = build_ephemeral_key_with_db(&base_p, &db);
    let check_diff = |mut p: PersonRecord, f: &dyn Fn(&mut PersonRecord)| {
        f(&mut p);
        assert_ne!(k_base, build_ephemeral_key_with_db(&p, &db));
    };
    check_diff(base_p.clone(), &|p| {
        p.way_nodes_open = Some(json!({"am": [0, 1, 2]}));
    });
    check_diff(base_p.clone(), &|p| p.avatar_way_id = Some("kiem".into()));
    check_diff(base_p.clone(), &|p| {
        p.diagram_preset_foreseen = Some(diag("luc_hop", 2));
    });
    let mut p_cap = base_p.clone();
    p_cap.capabilities = Some(json!([7, 12]));
    assert_ne!(k_base, build_ephemeral_key_with_db(&p_cap, &db));

    db.items.get_mut(iid).expect("i501").attack = Some(80.0);
    assert_ne!(k_base, build_ephemeral_key_with_db(&base_p, &db));
    db.items.get_mut(iid).expect("i501").attack = Some(25.0);

    let mut npc = base_p;
    npc.is_player = false;
    let at = |s| build_ephemeral_key_at_season(&npc, Some(&db), Some(s));
    let k_s0 = at(4800);
    assert!(k_s0 != at(4840) && k_s0 == at(4800));
    assert_ne!(build_ephemeral_key(&npc), build_ephemeral_key(&p_cap));
}

#[test]
fn p3_14_preflight_if_tag_strict_no_extra_element_chain() {
    let input = PreflightInput {
        candidate_arts: vec![PreflightArt {
            id: "fire_strike".into(),
            name: "Fire Strike".into(),
            element: "fire".into(),
            tags: vec!["palm".into()],
            is_offensive: true,
            ..PreflightArt::default()
        }],
        art_tag_grants: vec![
            ArtTagGrantRule {
                if_tag: "hoa".into(),
                add_tags: vec!["ember".into()],
                also_element: Some("metal".into()),
            },
            ArtTagGrantRule {
                if_tag: "metal".into(),
                add_tags: vec!["chained_from_extra".into()],
                also_element: None,
            },
        ],
        ..PreflightInput::default()
    };
    let rep = analyze_preflight(&input);
    assert_eq!(rep.resolved_arts.len(), 1);
    let tags = &rep.resolved_arts[0].tags;
    assert!(tags.iter().any(|t| t == "ember") && !tags.iter().any(|t| t == "chained_from_extra"));
}
