//! Wave 17 Sub-Lane `1A-data-state` regression tests for `RC17-1A-01` (`IC-W17-M1-01`).

use std::io::Read;
use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{EventId, ItemId, PersonId, PlaceId, ProvinceId, RegionId, SectId, TieId};
use sim_data::records_world::HerbSiteRecord;
use sim_data::{
    DiagramSlotRecord, EventRecord, GreatProjectRecord, ItemRecord, NpcTraitsRecord,
    PersonBondRecord, PersonDiagramRecord, PersonRecord, PersonTechRecord, PlaceLocalRecord,
    PlaceRecord, ProvinceRecord, RatingRecord, RegionRecord, SectRecord, TieRecord,
};
use sim_state::{WorldDb, import_godot_json_save, normalize_world_empty_sentinels};

fn y200_bytes() -> Result<Vec<u8>, std::io::Error> {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut file = std::fs::File::open(&path)?;
    let mut bytes = Vec::new();
    file.read_to_end(&mut bytes)?;
    Ok(bytes)
}

fn is_empty_opt_str(slot: &Option<String>) -> bool {
    slot.as_deref().is_some_and(str::is_empty)
}

fn is_empty_opt_val(slot: &Option<Value>) -> bool {
    slot.as_ref()
        .and_then(Value::as_str)
        .is_some_and(str::is_empty)
}

fn count_empty_sentinels(db: &WorldDb) -> Vec<String> {
    let mut hits = Vec::new();
    for (id, p) in db.people.iter() {
        for (field, slot) in [
            ("nickname", &p.nickname),
            ("gender", &p.gender),
            ("death_cause", &p.death_cause),
            ("created_by", &p.created_by),
            ("visual_age_band", &p.visual_age_band),
            ("origin", &p.origin),
            ("archetype", &p.archetype),
            ("birth_mode", &p.birth_mode),
            ("role", &p.role),
            ("species", &p.species),
            ("portrait_path", &p.portrait_path),
            ("cast_key", &p.cast_key),
            ("authored_rank", &p.authored_rank),
            ("build_source", &p.build_source),
            ("canonical_dao", &p.canonical_dao),
            ("dao_facet", &p.dao_facet),
            ("dao_lineage_id", &p.dao_lineage_id),
            ("su_mon_lineage_id", &p.su_mon_lineage_id),
            ("sect_id", &p.sect_id),
            ("sect_rank", &p.sect_rank),
            ("last_sect_id", &p.last_sect_id),
            ("last_sect_rank", &p.last_sect_rank),
            ("clan_id", &p.clan_id),
            ("family_id", &p.family_id),
            ("location_id", &p.location_id),
            ("home_id", &p.home_id),
            ("birthplace", &p.birthplace),
            ("owner_id", &p.owner_id),
            ("parent_id", &p.parent_id),
            ("co_parent_id", &p.co_parent_id),
            ("master_id", &p.master_id),
            ("spouse_id", &p.spouse_id),
            ("marital_status", &p.marital_status),
            ("served_under", &p.served_under),
            ("natal_item_id", &p.natal_item_id),
            ("tree_baseline", &p.tree_baseline),
            ("main_tech", &p.main_tech),
            ("second_tech", &p.second_tech),
            ("avatar_way_id", &p.avatar_way_id),
            ("stored_jade_art", &p.stored_jade_art),
            ("si_chosen_tag", &p.si_chosen_tag),
            ("former_sect_id", &p.former_sect_id),
            ("signature_forged_item_name", &p.signature_forged_item_name),
        ] {
            if is_empty_opt_str(slot) {
                hits.push(format!("people[{id}].{field}"));
            }
        }
        for (field, slot) in [
            ("late_spouse", &p.late_spouse),
            ("late_dao_lu", &p.late_dao_lu),
            ("background", &p.background),
        ] {
            if is_empty_opt_val(slot) {
                hits.push(format!("people[{id}].{field}"));
            }
        }
    }
    for (id, it) in db.items.iter() {
        for (field, slot) in [
            ("owner_id", &it.owner_id),
            ("kind", &it.kind),
            ("name", &it.name),
            ("name_en", &it.name_en),
            ("name_vi", &it.name_vi),
            ("name_key", &it.name_key),
            ("element", &it.element),
            ("base", &it.base),
            ("template_id", &it.template_id),
            ("tech_id", &it.tech_id),
            ("tech_kind", &it.tech_kind),
            ("diagram_id", &it.diagram_id),
            ("family_id", &it.family_id),
            ("species", &it.species),
            ("species_id", &it.species_id),
            ("maker_id", &it.maker_id),
            ("consignor_id", &it.consignor_id),
            ("consigned_auction_id", &it.consigned_auction_id),
            ("origin_market", &it.origin_market),
            ("par_key", &it.par_key),
            ("tier_name", &it.tier_name),
            ("sealed_art_id", &it.sealed_art_id),
            ("sealed_element", &it.sealed_element),
            ("named", &it.named),
        ] {
            if is_empty_opt_str(slot) {
                hits.push(format!("items[{id}].{field}"));
            }
        }
    }
    for (id, pl) in db.places.iter() {
        for (field, slot) in [
            ("name_han", &pl.name_han),
            ("former_name", &pl.former_name),
            ("gloss", &pl.gloss),
            ("place_type", &pl.place_type),
            ("kind", &pl.kind),
            ("region_id", &pl.region_id),
            ("province_id", &pl.province_id),
            ("sect_id", &pl.sect_id),
            ("famous_site_key", &pl.famous_site_key),
        ] {
            if is_empty_opt_str(slot) {
                hits.push(format!("places[{id}].{field}"));
            }
        }
        if pl.local.as_ref().is_some_and(|l| is_empty_opt_str(&l.ore)) {
            hits.push(format!("places[{id}].local.ore"));
        }
        if pl
            .herb_site
            .as_ref()
            .is_some_and(|h| is_empty_opt_str(&h.main_herb))
        {
            hits.push(format!("places[{id}].herb_site.main_herb"));
        }
        for (field, slot) in [
            ("holder", &pl.holder),
            ("owner_key", &pl.owner_key),
            ("hall_of", &pl.hall_of),
        ] {
            if is_empty_opt_val(slot) {
                hits.push(format!("places[{id}].{field}"));
            }
        }
    }
    for (id, pv) in db.provinces.iter() {
        for (field, slot) in [
            ("kind", &pv.kind),
            ("seat_kind", &pv.seat_kind),
            ("seat_place", &pv.seat_place),
        ] {
            if is_empty_opt_str(slot) {
                hits.push(format!("provinces[{id}].{field}"));
            }
        }
        if is_empty_opt_val(&pv.main_good) {
            hits.push(format!("provinces[{id}].main_good"));
        }
    }
    for (id, reg) in db.regions.iter() {
        if is_empty_opt_str(&reg.name_han) {
            hits.push(format!("regions[{id}].name_han"));
        }
        if is_empty_opt_str(&reg.gloss) {
            hits.push(format!("regions[{id}].gloss"));
        }
        if is_empty_opt_val(&reg.holder) {
            hits.push(format!("regions[{id}].holder"));
        }
    }
    for (id, sc) in db.sects.iter() {
        for (field, slot) in [
            ("name_han", &sc.name_han),
            ("gloss", &sc.gloss),
            ("kind", &sc.kind),
            ("state", &sc.state),
            ("status", &sc.status),
            ("alignment", &sc.alignment),
            ("alignment_name", &sc.alignment_name),
            ("archetype", &sc.archetype),
            ("specialty", &sc.specialty),
            ("hq_place_id", &sc.hq_place_id),
            ("region_id", &sc.region_id),
            ("leader_id", &sc.leader_id),
            ("lord_id", &sc.lord_id),
            ("cause", &sc.cause),
        ] {
            if is_empty_opt_str(slot) {
                hits.push(format!("sects[{id}].{field}"));
            }
        }
        for (field, slot) in [("doctrine", &sc.doctrine), ("ruin_slot", &sc.ruin_slot)] {
            if is_empty_opt_val(slot) {
                hits.push(format!("sects[{id}].{field}"));
            }
        }
    }
    for (id, gp) in db.great_projects.iter() {
        for (field, slot) in [
            ("founder_sect_id", &gp.founder_sect_id),
            ("owner_player_id", &gp.owner_player_id),
            ("custom_name_en", &gp.custom_name_en),
            ("custom_name_vi", &gp.custom_name_vi),
            ("lore_en", &gp.lore_en),
            ("lore_vi", &gp.lore_vi),
        ] {
            if is_empty_opt_str(slot) {
                hits.push(format!("great_projects[{id}].{field}"));
            }
        }
    }
    for (id, tie) in db.ties.iter() {
        if is_empty_opt_val(&tie.favour) {
            hits.push(format!("ties[{id}].favour"));
        }
        if is_empty_opt_val(&tie.outside_cap) {
            hits.push(format!("ties[{id}].outside_cap"));
        }
    }
    for (id, rt) in db.ratings.iter() {
        for (field, slot) in [
            ("state", &rt.state),
            ("sig", &rt.sig),
            ("version", &rt.version),
        ] {
            if is_empty_opt_str(slot) {
                hits.push(format!("ratings[{id}].{field}"));
            }
        }
    }
    for (id, ev) in db.events.iter() {
        for (field, slot) in [
            ("event_type", &ev.event_type),
            ("kind", &ev.kind),
            ("text_key", &ev.text_key),
        ] {
            if is_empty_opt_str(slot) {
                hits.push(format!("events[{id}].{field}"));
            }
        }
    }
    hits
}

#[test]
fn y200_import_has_zero_empty_string_sentinels_on_optional_fields() {
    let bytes = y200_bytes().expect("read y200_prestate.json");
    let imported = import_godot_json_save(&bytes).expect("import y200");
    let db = &imported.db;

    let p5267 = db
        .people
        .get(PersonId::from_u32(5267).expect("p5267"))
        .expect("p5267 exists");
    assert_eq!(p5267.sect_id, None);
    assert_eq!(p5267.sect_rank, None);
    assert_eq!(p5267.natal_item_id, None);
    assert_eq!(p5267.second_tech, None);
    assert_eq!(p5267.master_id, None);
    assert_eq!(p5267.parent_id, None);
    assert_eq!(p5267.owner_id, None);
    assert_eq!(p5267.death_cause, None);
    assert_eq!(p5267.background, None);

    let l181_gp = db.great_projects.get("l181").expect("l181 great project");
    assert_eq!(l181_gp.founder_sect_id, None);
    assert_eq!(l181_gp.owner_player_id, None);

    let bounty_towns: Vec<_> = db
        .places
        .values()
        .filter(|pl| pl.bounties == Some(true))
        .collect();
    assert_eq!(bounty_towns.len(), 94, "expected 94 Y200 bounty towns");
    assert!(
        bounty_towns.iter().all(|pl| !is_empty_opt_str(&pl.sect_id)),
        "all bounty towns must have None (not Some(\"\")) when unowned"
    );

    let hits = count_empty_sentinels(db);
    assert!(
        hits.is_empty(),
        "found {} unnormalized empty-string sentinel(s): {:?}",
        hits.len(),
        &hits[..hits.len().min(20)]
    );

    // Non-optional String fields remain intact.
    assert!(
        db.great_projects.values().any(|gp| gp.work_mode.is_empty()),
        "non-optional GreatProjectRecord.work_mode remains untouched"
    );
    for fu in db.event_store.followups.values() {
        let _ = (
            fu.hook.as_str(),
            fu.hook_place_id.as_str(),
            fu.chain_id.as_str(),
            fu.followup_of.as_str(),
        );
    }
    for st in db.event_store.stories.values() {
        let _ = st.stage_fired.as_str();
    }

    db.audit().expect("post-import audit passes");
    assert!(
        db.ledger_gap().abs() < 1e-5,
        "Formula H gap={}",
        db.ledger_gap()
    );
}

#[test]
fn normalize_world_empty_sentinels_preserves_non_empty_and_clears_nested_optionals() {
    let mut db = WorldDb::new();

    let p1 = PersonId::from_u32(1).expect("p1");
    let mut techs = sim_core::OrdMap::new();
    techs.insert(
        "t1".to_owned(),
        PersonTechRecord {
            id: Some(String::new()),
            source: Some("sect".to_owned()),
            ..PersonTechRecord::default()
        },
    );
    db.people.insert_with_id(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Tester".to_owned(),
            sect_id: Some(String::new()),
            home_id: Some("l1".to_owned()),
            late_spouse: Some(Value::String(String::new())),
            late_dao_lu: Some(json!({"id": "p2", "name": "Dao Lu"})),
            background: Some(Value::String(String::new())),
            bond: Some(PersonBondRecord {
                keeper: Some(String::new()),
                rider: Some("p9".to_owned()),
                event: Some(String::new()),
                ..PersonBondRecord::default()
            }),
            npc_traits: Some(NpcTraitsRecord {
                calling: Some(String::new()),
                upbringing: Some("scholar".to_owned()),
                lifestyle: Some(String::new()),
                ..NpcTraitsRecord::default()
            }),
            diagram: Some(PersonDiagramRecord {
                id: "luc_hop".to_owned(),
                diagram_id: Some(String::new()),
                lay_mode: Some("auto".to_owned()),
                offense_talisman: Some(String::new()),
                defense_talisman: Some("tal_1".to_owned()),
                slots: vec![DiagramSlotRecord {
                    art_id: Some(String::new()),
                    condition: Some("low_hp".to_owned()),
                }],
                ..PersonDiagramRecord::default()
            }),
            techniques: techs,
            ..PersonRecord::default()
        },
    );

    let l1 = PlaceId::from_u32(1).expect("l1");
    db.places.insert_with_id(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Salt Town".to_owned(),
            sect_id: Some(String::new()),
            holder: Some(Value::String(String::new())),
            owner_key: Some(Value::String(String::new())),
            hall_of: Some(Value::String(String::new())),
            local: Some(PlaceLocalRecord {
                ore: Some(String::new()),
                ..PlaceLocalRecord::default()
            }),
            herb_site: Some(HerbSiteRecord {
                main_herb: Some(String::new()),
                ..HerbSiteRecord::default()
            }),
            ..PlaceRecord::default()
        },
    );

    let i1 = ItemId::from_u32(1).expect("i1");
    db.items.insert_with_id(
        i1,
        ItemRecord {
            id: "i1".to_owned(),
            element: Some(String::new()),
            maker_id: Some("p1".to_owned()),
            ..ItemRecord::default()
        },
    );

    let v1 = ProvinceId::from_u32(1).expect("v1");
    db.provinces.insert_with_id(
        v1,
        ProvinceRecord {
            id: "v1".to_owned(),
            seat_place: Some(String::new()),
            main_good: Some(Value::String(String::new())),
            ..ProvinceRecord::default()
        },
    );

    let r1 = RegionId::from_u32(1).expect("r1");
    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            gloss: Some(String::new()),
            holder: Some(Value::String(String::new())),
            ..RegionRecord::default()
        },
    );

    let s1 = SectId::from_u32(1).expect("s1");
    db.sects.insert_with_id(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            leader_id: Some(String::new()),
            doctrine: Some(Value::String(String::new())),
            ruin_slot: Some(Value::String(String::new())),
            ..SectRecord::default()
        },
    );

    let t1 = TieId::from_u32(1).expect("t1");
    db.ties.insert_with_id(
        t1,
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            favour: Some(Value::String(String::new())),
            outside_cap: Some(Value::String(String::new())),
            ..TieRecord::default()
        },
    );

    let e1 = EventId::from_u32(1).expect("e1");
    db.events.insert_with_id(
        e1,
        EventRecord {
            id: "e1".to_owned(),
            event_type: Some(String::new()),
            kind: Some("duel".to_owned()),
            text: String::new(),
            text_key: Some(String::new()),
            ..EventRecord::default()
        },
    );

    db.ratings.insert(
        "p1".to_owned(),
        RatingRecord {
            id: "p1".to_owned(),
            sig: Some(String::new()),
            state: Some("ready".to_owned()),
            ..RatingRecord::default()
        },
    );
    db.great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "l1".to_owned(),
            founder_sect_id: Some(String::new()),
            owner_player_id: Some(String::new()),
            work_mode: String::new(),
            ..GreatProjectRecord::default()
        },
    );

    normalize_world_empty_sentinels(&mut db);

    assert!(count_empty_sentinels(&db).is_empty());

    let p = db.people.get(p1).expect("p1");
    assert_eq!(p.home_id.as_deref(), Some("l1"));
    assert_eq!(p.late_dao_lu, Some(json!({"id": "p2", "name": "Dao Lu"})));
    let bond = p.bond.as_ref().expect("bond");
    assert_eq!(bond.keeper, None);
    assert_eq!(bond.rider.as_deref(), Some("p9"));
    assert_eq!(bond.event, None);
    let nt = p.npc_traits.as_ref().expect("npc_traits");
    assert_eq!(nt.calling, None);
    assert_eq!(nt.upbringing.as_deref(), Some("scholar"));
    assert_eq!(nt.lifestyle, None);
    let diag = p.diagram.as_ref().expect("diagram");
    assert_eq!(diag.diagram_id, None);
    assert_eq!(diag.lay_mode.as_deref(), Some("auto"));
    assert_eq!(diag.offense_talisman, None);
    assert_eq!(diag.defense_talisman.as_deref(), Some("tal_1"));
    assert_eq!(diag.slots[0].art_id, None);
    assert_eq!(diag.slots[0].condition.as_deref(), Some("low_hp"));
    let tech = p.techniques.get("t1").expect("t1");
    assert_eq!(tech.id, None);
    assert_eq!(tech.source.as_deref(), Some("sect"));

    assert_eq!(
        db.items.get(i1).expect("i1").maker_id.as_deref(),
        Some("p1")
    );
    assert_eq!(db.events.get(e1).expect("e1").kind.as_deref(), Some("duel"));
    assert_eq!(
        db.ratings.get("p1").expect("rt").state.as_deref(),
        Some("ready")
    );
}
