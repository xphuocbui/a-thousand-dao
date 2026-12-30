//! Wave 18 Sub-Lane `3B-world-provinces-sects-duels` regression suite (`RC18-3B-01..03`).

use std::num::NonZeroU32;

use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId, gmath};
use sim_data::records_world::ProvinceNeighbourEntry;
use sim_data::{PersonRecord, PlaceRecord, ProvinceRecord, RegionRecord, SectRecord};
use sim_state::WorldDb;
use sim_world::demographics::duels::{DuelConfig, run_s5_duels};
use sim_world::provinces::map_change::{CAUSE_GOD_SHATTER, transfer};
use sim_world::sects::politics::{S3Config, run_s3_sects};
use sim_world::sects::wars::{WarRecord, open_war};
use sim_world::ties::enqueue_tie_op;

fn nz(raw: u32) -> NonZeroU32 {
    NonZeroU32::new(raw).unwrap_or(NonZeroU32::MIN)
}

fn mk_person(db: &mut WorldDb, raw: u32, name: &str, sect_id: Option<&str>) -> PersonId {
    let pid = PersonId::new(nz(raw));
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            name: name.to_owned(),
            alive: true,
            is_player: false,
            age: 40.0,
            realm_index: 2,
            power: Some(100.0),
            vitality: 1.0,
            sect_id: sect_id.map(str::to_owned),
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    pid
}

fn mk_place(db: &mut WorldDb, raw: u32, name: &str, region_id: &str, holder: &str) -> PlaceId {
    let pl_id = PlaceId::new(nz(raw));
    let holder_val = (!holder.is_empty()).then(|| Value::String(holder.to_owned()));
    db.places.insert(
        pl_id,
        PlaceRecord {
            id: pl_id.to_string(),
            name: name.to_owned(),
            region_id: Some(region_id.to_owned()),
            holder: holder_val.clone(),
            territory: holder_val,
            ..PlaceRecord::default()
        },
    );
    pl_id
}

fn mk_region(
    db: &mut WorldDb,
    raw: u32,
    name: &str,
    holder: &str,
    places: Vec<String>,
) -> RegionId {
    let rid = RegionId::new(nz(raw));
    db.regions.insert(
        rid,
        RegionRecord {
            id: rid.to_string(),
            name: name.to_owned(),
            holder: (!holder.is_empty()).then(|| Value::String(holder.to_owned())),
            places,
            ..RegionRecord::default()
        },
    );
    rid
}

fn mk_province(
    db: &mut WorldDb,
    raw: u32,
    region_id: &str,
    neighbours: Vec<(&str, &str)>,
) -> ProvinceId {
    let vid = ProvinceId::new(nz(raw));
    db.provinces.insert(
        vid,
        ProvinceRecord {
            id: vid.to_string(),
            region_id: region_id.to_owned(),
            neighbours: neighbours
                .into_iter()
                .map(|(nb, _)| ProvinceNeighbourEntry {
                    province: nb.to_owned(),
                    border: 1,
                })
                .collect(),
            ..ProvinceRecord::default()
        },
    );
    vid
}

fn mk_great_sect(
    db: &mut WorldDb,
    raw: u32,
    name: &str,
    region_id: &str,
    hq_place: &str,
    doctrine: Option<&str>,
    expansion: i64,
) -> SectId {
    let sid = SectId::new(nz(raw));
    let rec = SectRecord {
        id: sid.to_string(),
        key: format!("sect_{raw}"),
        name: name.to_owned(),
        kind: Some("great".to_owned()),
        status: Some("active".to_owned()),
        state: Some("steady".to_owned()),
        region_id: Some(region_id.to_owned()),
        regions: vec![region_id.to_owned()],
        hq_place_id: Some(hq_place.to_owned()),
        doctrine: doctrine.map(|d| Value::String(d.to_owned())),
        s0: Some(json!(100.0)),
        dials: Some(json!({
            "tax": 2,
            "expansion": expansion,
            "openness": 2,
            "war_readiness": 3,
            "recruitment": 2,
        })),
        ..SectRecord::default()
    };
    db.sects.insert(sid, rec);
    db.ledger.seed_balance(&sim_state::Holder::Sect(sid), 200.0);
    sid
}

fn compute_war_dws(seed: u64, war_id: &str, year: i32, season: u32, sa: f64, sd: f64) -> i64 {
    let abs_season = i64::from(year) * 4 + i64::from(season);
    let mut wrng = GodotPcg32::keyed_str(&format!("{seed}:war:{war_id}:{abs_season}"));
    let ea = 0.85 + f64::from(wrng.randf()) * (1.15 - 0.85);
    let ed = 0.85 + f64::from(wrng.randf()) * (1.15 - 0.85);
    let ta = sa * ea;
    let td = sd * ed;
    gmath::round(20.0 * (ta - td) / (ta + td).max(1e-9)) as i64
}

fn strength_fixture(db: &mut WorldDb, sid: SectId, head_raw: u32, base_realm_members: usize) {
    let sid_s = sid.to_string();
    let head = mk_person(db, head_raw, &format!("Head{head_raw}"), Some(&sid_s));
    if let Some(p) = db.people.get_mut(head) {
        p.realm_index = 4;
    }
    if let Some(s) = db.sects.get_mut(sid) {
        s.leader_id = Some(head.to_string());
    }
    let _ = base_realm_members;
}

fn set_relation(db: &mut WorldDb, a: SectId, b: SectId, rel: &str, attitude: f64) {
    let a_s = a.to_string();
    let b_s = b.to_string();
    if let Some(sa) = db.sects.get_mut(a) {
        let mut r = sa
            .relation
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        r.insert(b_s.clone(), json!(rel));
        sa.relation = Some(Value::Object(r));
        let mut att = sa
            .attitude
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        att.insert(b_s, json!(attitude));
        sa.attitude = Some(Value::Object(att));
    }
    if let Some(sb) = db.sects.get_mut(b) {
        let mut r = sb
            .relation
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        r.insert(a_s.clone(), json!(rel));
        sb.relation = Some(Value::Object(r));
        let mut att = sb
            .attitude
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        att.insert(a_s, json!(attitude));
        sb.attitude = Some(Value::Object(att));
    }
}

#[test]
fn rc18_3b_01_map_change_transfer_empty_sect_writes_none_and_clean_prose() {
    let mut db = WorldDb::new();
    let s1 = mk_great_sect(&mut db, 1, "Thanh Vân Tông", "r1", "l1", None, 2);
    let s1_s = s1.to_string();

    let l1 = mk_place(&mut db, 1, "Thanh Vân HQ", "r1", &s1_s);
    let l2 = mk_place(&mut db, 2, "Cổ Đạo", "r2", &s1_s);
    let l3 = mk_place(&mut db, 3, "Bắc Phong", "r1", &s1_s);
    let l4 = mk_place(&mut db, 4, "Nam Sơn", "r2", "");
    let r1 = mk_region(
        &mut db,
        1,
        "Thanh Vân Châu",
        &s1_s,
        vec![l1.to_string(), l3.to_string()],
    );
    let _r2 = mk_region(
        &mut db,
        2,
        "Nam Hải",
        "",
        vec![l2.to_string(), l4.to_string()],
    );

    // Place transfer with empty sect_id and CAUSE_GOD_SHATTER.
    assert!(transfer(
        &mut db,
        &l1.to_string(),
        "",
        1202,
        0,
        CAUSE_GOD_SHATTER
    ));
    let pl1 = db.places.get(l1).expect("l1 exists");
    assert!(
        pl1.holder.is_none(),
        "l1.holder must be None, got {:?}",
        pl1.holder
    );
    assert!(
        pl1.territory.is_none(),
        "l1.territory must be None, got {:?}",
        pl1.territory
    );

    // Place transfer with whitespace-only sect_id and empty cause.
    assert!(transfer(&mut db, &l2.to_string(), "   ", 1202, 0, ""));
    let pl2 = db.places.get(l2).expect("l2 exists");
    assert!(pl2.holder.is_none(), "l2.holder must be None");
    assert!(pl2.territory.is_none(), "l2.territory must be None");

    // Region transfer with empty sect_id clears region holder and child place holders/territories.
    assert!(transfer(
        &mut db,
        &r1.to_string(),
        "",
        1202,
        1,
        CAUSE_GOD_SHATTER
    ));
    let reg1 = db.regions.get(r1).expect("r1 exists");
    assert!(
        reg1.holder.is_none(),
        "r1.holder must be None, got {:?}",
        reg1.holder
    );
    let pl3 = db.places.get(l3).expect("l3 exists");
    assert!(pl3.holder.is_none(), "l3.holder must be None");
    assert!(pl3.territory.is_none(), "l3.territory must be None");

    // Inspect all logged territory_change events for unclaimed prose and zero empty strings in `people`.
    let events: Vec<_> = db
        .events
        .iter()
        .map(|(_, ev)| ev)
        .filter(|ev| ev.event_type.as_deref() == Some("territory_change"))
        .collect();
    assert_eq!(
        events.len(),
        3,
        "expected 3 unclaimed territory_change events"
    );
    for ev in &events {
        assert!(
            !ev.people
                .iter()
                .any(|v| v.as_str().is_some_and(str::is_empty)),
            "event.people must never contain empty string: {:?}",
            ev.people
        );
        let en = ev.text.as_str();
        assert!(
            en.contains("became unclaimed"),
            "EN prose must state unclaimed, got: {en}"
        );
        assert!(
            !en.contains("passed to  (") && !en.contains("passed to ."),
            "EN prose must not contain blank sect name: {en}"
        );
        let vi = ev
            .text_params
            .as_ref()
            .and_then(|tp| tp.get("vi"))
            .and_then(Value::as_str)
            .unwrap_or("");
        assert!(
            vi.contains("trở thành vô chủ"),
            "VI prose must state unclaimed, got: {vi}"
        );
    }

    // Normal non-empty transfer still writes Some(sect_id) and standard prose.
    assert!(transfer(
        &mut db,
        &l4.to_string(),
        &s1_s,
        1202,
        2,
        "conquest"
    ));
    let pl4 = db.places.get(l4).expect("l4 exists");
    assert_eq!(pl4.holder, Some(Value::String(s1_s.clone())));
    assert_eq!(pl4.territory, Some(Value::String(s1_s.clone())));
    let last_ev = db
        .events
        .iter()
        .map(|(_, ev)| ev)
        .next_back()
        .expect("normal transfer event");
    assert!(last_ev.people.iter().any(|v| v.as_str() == Some(&s1_s)));
    assert!(last_ev.text.contains("passed to Thanh Vân Tông"));
}

#[test]
fn rc18_3b_02_duels_honor_queued_pin_ket_nghia_and_pin_su_do() {
    let lethal_cfg = DuelConfig {
        event_chance_per_season: 1.0,
        duel_kill_p: 1.0,
        duel_kill_p_max: 1.0,
        ..DuelConfig::default()
    };

    // Queued `pin_ket_nghia` and `pin_su_do` via `enqueue_tie_op` (`w_tie_queue["queue"]`).
    for op_kind in ["pin_ket_nghia", "pin_su_do"] {
        let mut db = WorldDb::new();
        let a = mk_person(&mut db, 1, "Alpha", None);
        let b = mk_person(&mut db, 2, "Beta", None);
        enqueue_tie_op(&mut db, op_kind, a, b, json!({}));
        let mut rng = GodotPcg32::from_seed(123);
        let res = run_s5_duels(&mut db, &lethal_cfg, 1202, 0, 123, &mut rng);
        assert!(res.duel_fired, "expected duel to fire for {op_kind}");
        assert!(
            !res.lethal,
            "queued {op_kind} in w_tie_queue['queue'] must prevent lethal duel before S8b_ties"
        );
        assert!(db.people.get(a).is_some_and(|p| p.alive));
        assert!(db.people.get(b).is_some_and(|p| p.alive));
    }

    // Legacy/alternate `"items"` queue key fallback with `pin_ket_nghia`.
    {
        let mut db = WorldDb::new();
        let a = mk_person(&mut db, 1, "Alpha", None);
        let b = mk_person(&mut db, 2, "Beta", None);
        db.world
            .w_tie_queue
            .get_or_insert_with(Default::default)
            .insert(
                "items".to_owned(),
                json!([{"op": "pin_ket_nghia", "a": a.to_string(), "b": b.to_string()}]),
            );
        let mut rng = GodotPcg32::from_seed(456);
        let res = run_s5_duels(&mut db, &lethal_cfg, 1202, 0, 456, &mut rng);
        assert!(res.duel_fired);
        assert!(
            !res.lethal,
            "queued pin_ket_nghia in w_tie_queue['items'] must prevent lethal duel"
        );
    }

    // Betrayal memory overrides queued protection (control proof that protection caused survival).
    {
        let mut db = WorldDb::new();
        let a = mk_person(&mut db, 1, "Alpha", None);
        let b = mk_person(&mut db, 2, "Beta", None);
        if let Some(pa) = db.people.get_mut(a) {
            pa.memories.push(json!({
                "kind": "betrayal",
                "ref_id": b.to_string(),
            }));
        }
        enqueue_tie_op(&mut db, "pin_ket_nghia", a, b, json!({}));
        let mut rng = GodotPcg32::from_seed(789);
        let res = run_s5_duels(&mut db, &lethal_cfg, 1202, 0, 789, &mut rng);
        assert!(res.duel_fired);
        assert!(
            res.lethal,
            "betrayal memory must override queued pin_ket_nghia protection"
        );
    }
}

fn build_compact_world(
    ck_enabled: bool,
) -> (WorldDb, SectId, SectId, SectId, OrdMap<SectId, [usize; 5]>) {
    let mut db = WorldDb::new();
    let s1 = mk_great_sect(
        &mut db,
        1,
        "Thiên Xu Tông",
        "r1",
        "l1",
        ck_enabled.then_some("compact_keeper"),
        1,
    );
    let s2 = mk_great_sect(&mut db, 2, "Xích Diễm Tông", "r2", "l2", None, 3);
    let s3 = mk_great_sect(&mut db, 3, "Băng Tâm Môn", "r3", "l3", None, 1);

    let s1_s = s1.to_string();
    let s2_s = s2.to_string();
    let s3_s = s3.to_string();

    let l1 = mk_place(&mut db, 1, "Thiên Xu Phong", "r1", &s1_s);
    let l2 = mk_place(&mut db, 2, "Xích Diễm Phong", "r2", &s2_s);
    let mut l3_site = PlaceRecord {
        id: "l3".to_owned(),
        name: "Băng Ngọc Mỏ".to_owned(),
        region_id: Some("r3".to_owned()),
        holder: Some(Value::String(s3_s.clone())),
        territory: Some(Value::String(s3_s.clone())),
        site: Some(json!({"resource": "spirit_ore", "base_output": 50.0, "last_output": 50.0})),
        ..PlaceRecord::default()
    };
    l3_site.id = PlaceId::new(nz(3)).to_string();
    db.places.insert(PlaceId::new(nz(3)), l3_site);

    let _r1 = mk_region(&mut db, 1, "Thiên Xu Châu", &s1_s, vec![l1.to_string()]);
    let _r2 = mk_region(&mut db, 2, "Xích Diễm Châu", &s2_s, vec![l2.to_string()]);
    let _r3 = mk_region(&mut db, 3, "Băng Tâm Châu", &s3_s, vec!["l3".to_owned()]);

    // Border graph: r1 <-> r2 <-> r3.
    let _p1 = mk_province(&mut db, 1, "r1", vec![("v2", "r2")]);
    let _p2 = mk_province(&mut db, 2, "r2", vec![("v1", "r1"), ("v3", "r3")]);
    let _p3 = mk_province(&mut db, 3, "r3", vec![("v2", "r2")]);

    strength_fixture(&mut db, s1, 10, 4);
    strength_fixture(&mut db, s2, 20, 2);
    strength_fixture(&mut db, s3, 30, 1);

    let mut counts: OrdMap<SectId, [usize; 5]> = OrdMap::new();
    // Realm weights in `strengths()` yield s1 > s2 * 1.2 * 1.15 and s2 > s3 * 1.15.
    counts.insert(s1, [20, 15, 10, 6, 3]);
    counts.insert(s2, [8, 6, 4, 2, 1]);
    counts.insert(s3, [4, 2, 1, 0, 0]);

    db.world
        .w_storyteller_rules
        .get_or_insert_with(Default::default)
        .insert("war_mult".to_owned(), json!(10.0));

    (db, s1, s2, s3, counts)
}

#[test]
fn rc18_3b_03_compact_keeper_breach_on_declare_and_active_ws_intervene() {
    // Part (a): stronger Great Sect declaring a site/vassal/region war on weaker Great Sect gains +1.0 breach.
    {
        let (mut db, _s1, s2, s3, counts) = build_compact_world(false);
        // Set s1 inactive so only s2 -> s3 is eligible.
        if let Some(s1_rec) = db.sects.get_mut(SectId::new(nz(1))) {
            s1_rec.status = Some("inactive".to_owned());
        }
        set_relation(&mut db, s2, s3, "peace", -60.0);
        let before_breach = db
            .sects
            .get(s2)
            .and_then(|s| s.compact_breach)
            .unwrap_or(0.0);
        assert_eq!(before_breach, 0.0);

        let mut rng = GodotPcg32::from_seed(42);
        let _ = run_s3_sects(
            &mut db,
            &S3Config::default(),
            &counts,
            1205,
            0,
            42,
            &mut rng,
        )
        .expect("run_s3_sects");

        let wars = db
            .world
            .w_wars
            .as_ref()
            .and_then(|m| m.get("wars"))
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        let s2_war = wars.iter().find(|w| {
            w.get("a").and_then(Value::as_str) == Some(s2.to_string().as_str())
                && w.get("d").and_then(Value::as_str) == Some(s3.to_string().as_str())
        });
        assert!(
            s2_war.is_some(),
            "expected s2 to declare war on weaker s3, wars={wars:?}"
        );
        let goal = s2_war
            .and_then(|w| w.get("goal"))
            .and_then(Value::as_str)
            .unwrap_or("");
        assert!(
            matches!(goal, "site" | "vassal" | "region"),
            "expected conquest goal, got {goal}"
        );
        let after_breach = db
            .sects
            .get(s2)
            .and_then(|s| s.compact_breach)
            .unwrap_or(0.0);
        assert!(
            (after_breach - 1.0).abs() < 1e-9,
            "breach_on_declare_weaker must add +1.0, got {after_breach}"
        );
    }

    // Part (b): compact_keeper intervenes when active conquest warscore >= 15 (even with breach == 0),
    // and does NOT intervene when warscore == 14.
    let run_ck_case = |target_post_resolve_ws: i64| -> bool {
        let (mut db, s1, s2, s3, counts) = build_compact_world(true);
        set_relation(&mut db, s1, s2, "peace", 0.0);
        set_relation(&mut db, s1, s3, "peace", 0.0);
        if let Some(s2_rec) = db.sects.get_mut(s2) {
            s2_rec.compact_breach = Some(0.0);
        }
        let str_map = sim_world::sects::politics::strengths(&db, &counts);
        let s2_str = str_map.get(&s2).copied().unwrap_or(0.0);
        let s3_str = str_map.get(&s3).copied().unwrap_or(0.0);
        assert!(s3_str < s2_str, "fixture requires s3 weaker than s2");
        let war_id = format!("{s2}:{s3}");
        let dws = compute_war_dws(42, &war_id, 1205, 0, s2_str, s3_str);
        open_war(
            &mut db,
            &WarRecord {
                attacker: s2,
                defender: s3,
                goal: "site".to_owned(),
                target_region: Some("l3".to_owned()),
                warscore: target_post_resolve_ws - dws,
                goal_threshold: 36,
                started_year: 1204,
                started_season: 2,
            },
        );
        // Clear global AI war cooldown written by open_war? open_war does not set last_ai_war_year,
        // and verify last_ai_war_year is absent.
        let mut rng = GodotPcg32::from_seed(42);
        let _ = run_s3_sects(
            &mut db,
            &S3Config::default(),
            &counts,
            1205,
            0,
            42,
            &mut rng,
        )
        .expect("run_s3_sects");

        let wars = db
            .world
            .w_wars
            .as_ref()
            .and_then(|m| m.get("wars"))
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        let active_ws = wars
            .iter()
            .find(|w| {
                w.get("a").and_then(Value::as_str) == Some(s2.to_string().as_str())
                    && w.get("d").and_then(Value::as_str) == Some(s3.to_string().as_str())
            })
            .and_then(|w| w.get("warscore"))
            .and_then(Value::as_i64);
        assert_eq!(
            active_ws,
            Some(target_post_resolve_ws),
            "expected post-resolve warscore {target_post_resolve_ws}, wars={wars:?}"
        );
        wars.iter().any(|w| {
            w.get("a").and_then(Value::as_str) == Some(s1.to_string().as_str())
                && w.get("d").and_then(Value::as_str) == Some(s2.to_string().as_str())
                && w.get("goal").and_then(Value::as_str) == Some("compact_enforce")
        })
    };

    assert!(
        !run_ck_case(14),
        "compact_keeper must NOT intervene when active warscore == 14"
    );
    assert!(
        run_ck_case(15),
        "compact_keeper MUST intervene with compact_enforce when active warscore == 15 and breach == 0"
    );
}
