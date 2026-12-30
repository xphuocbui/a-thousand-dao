//! `T-005` (`RC-010`, `RC-011`) regression suite:
//! - Formation diagram catalog integrity (0 dead `adj` links, 0 orphan `adj_mod` nodes).
//! - Formation diagram Rule 3/5 partial-fill occupancy, `-` penalty cherry-picking prevention,
//!   plain-slot budget cap, and aliased tag/element matching (`sword`<->`saber`/`sabre`,
//!   `cd >= 5.0s` on `"heavy"`, `art.base.element` / `lightning` / `cold`, Soul & multi-step scaling).
//! - Non-talisman escape arts (`lantern-out`, `lightning-step`) opening escape channels & fleeing.
//! - Five curse-guarded cleanse arts (`quench`, `ash-of-the-effigy`, `bell-of-waking`,
//!   `shedding-bark`, `sweeping-the-floor`) cleansing their guarded curses live in combat.
//! - Default guards on unguarded pure utility arts preventing wasteful casts at full HP/Qi/clean state.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_combat::compiler::{
    LibraryData, apply_diagram_payload_to_profile, compile_build_json, compile_library,
    constants_from_game_data,
};
use sim_combat::engine::{Fight, run_fight};
use sim_combat::types::{
    ArtBase, ArtDef, ArtStepDef, Constants, FightOptions, LogKind, PhuBaoDef, PhuBaoPart, Profile,
    Setup, StatusSpec, TAG_NONE, fnv1a_64_nz, rebuild_art_ctx,
};
use sim_data::{DataVal, FsAssetSource, GameData};

struct Env {
    gd: GameData,
    k: Constants,
    lib: LibraryData,
}

fn env() -> Result<&'static Env, String> {
    static ENV: OnceLock<Result<Env, String>> = OnceLock::new();
    ENV.get_or_init(|| {
        let assets = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let src = FsAssetSource::new(assets, None);
        let gd = GameData::load(&src).map_err(|e| format!("load GameData: {e}"))?;
        let mut k = constants_from_game_data(&gd)?;
        let lib = compile_library(&mut k, &gd)?;
        Ok(Env { gd, k, lib })
    })
    .as_ref()
    .map_err(Clone::clone)
}

fn data_val_to_json(v: &DataVal) -> Value {
    match v {
        DataVal::Null => Value::Null,
        DataVal::Bool(b) => Value::Bool(*b),
        DataVal::Int(i) => Value::from(*i),
        DataVal::Float(f) => Value::from(*f),
        DataVal::Str(s) => Value::String(s.clone()),
        DataVal::List(l) => Value::Array(l.iter().map(data_val_to_json).collect()),
        DataVal::Map(m) => {
            let mut out = serde_json::Map::new();
            for (k, mv) in m.iter() {
                out.insert(k.clone(), data_val_to_json(mv));
            }
            Value::Object(out)
        }
    }
}

#[cfg(test)]
fn diagram_record_json(gd: &GameData, diag_id: &str) -> Value {
    let def = gd
        .crafting_diagrams
        .diagrams
        .get_by_key(diag_id)
        .unwrap_or_else(|| panic!("diagram {diag_id} missing"));
    let mut map = serde_json::Map::new();
    for (k, v) in def.fields.iter() {
        map.insert(k.clone(), data_val_to_json(v));
    }
    map.insert("id".to_owned(), json!(def.id));
    map.insert("grade".to_owned(), json!(def.grade));
    Value::Object(map)
}

fn mk_art(k: &Constants, id: &str, cd: f64, element_name: &str, tags: &[&str]) -> ArtDef {
    let el = k
        .el_names
        .iter()
        .position(|n| n == element_name)
        .unwrap_or(0) as i32;
    let mut art = ArtDef {
        base: ArtBase {
            id: id.to_owned(),
            c: 1.0,
            cost: 0.04,
            cd,
            element: el,
            dtype: k.dt_phys,
            m_mult: 1.0,
            charges: 1,
            talisman_tier: -1,
            talisman_stock: -1,
            talisman_cost_cd_mult: 1.0,
            tags: tags.iter().map(|t| k.intern_tag(t)).collect(),
            ..ArtBase::default()
        },
        ..ArtDef::default()
    };
    rebuild_art_ctx(&mut art, k);
    art
}

fn mk_free_talisman(k: &Constants, id: &str) -> ArtDef {
    let mut art = ArtDef {
        base: ArtBase {
            id: id.to_owned(),
            c: 1.0,
            cost: 0.0,
            cd: 2.0,
            element: 0,
            dtype: k.dt_phys,
            m_mult: 1.0,
            charges: 1,
            is_talisman: true,
            talisman_tier: 0,
            talisman_stock: 2,
            talisman_free_slot: true,
            talisman_cost_cd_mult: 1.0,
            tags: vec![k.intern_tag("talisman")],
            has_talisman_tag: true,
            ..ArtBase::default()
        },
        ..ArtDef::default()
    };
    rebuild_art_ctx(&mut art, k);
    art
}

#[test]
fn t005_crafting_diagrams_zero_dead_adj_links_and_zero_orphan_adj_mod() {
    let e = env().expect("env");
    let mut dead_adj = Vec::new();
    let mut orphan_adj_mod = Vec::new();
    let mut total_adj = 0usize;

    for (_, id, diag) in e.gd.crafting_diagrams.diagrams.iter() {
        let nodes = diag
            .fields
            .get("nodes")
            .and_then(DataVal::as_list)
            .expect("nodes");
        let links = diag
            .fields
            .get("links")
            .and_then(DataVal::as_list)
            .unwrap_or(&[]);

        for (lidx, l) in links.iter().enumerate() {
            if l.get("kind").and_then(DataVal::as_str) == Some("adj") {
                total_adj += 1;
                let a = l.get("a").and_then(DataVal::as_i64).unwrap_or(0) as usize;
                let b = l.get("b").and_then(DataVal::as_i64).unwrap_or(0) as usize;
                let ra = nodes
                    .get(a.saturating_sub(1))
                    .and_then(|n| n.get("rule"))
                    .and_then(|r| r.get("type"))
                    .and_then(DataVal::as_str);
                let rb = nodes
                    .get(b.saturating_sub(1))
                    .and_then(|n| n.get("rule"))
                    .and_then(|r| r.get("type"))
                    .and_then(DataVal::as_str);
                if ra != Some("adj_mod") && rb != Some("adj_mod") {
                    dead_adj.push(format!("{id} link[{lidx}] ({a}-{b}: {ra:?}/{rb:?})"));
                }
            }
        }

        for (nidx, n) in nodes.iter().enumerate() {
            let rtype = n
                .get("rule")
                .and_then(|r| r.get("type"))
                .and_then(DataVal::as_str);
            if rtype == Some("adj_mod") {
                let node_num = (nidx + 1) as i64;
                let has_adj = links.iter().any(|l| {
                    l.get("kind").and_then(DataVal::as_str) == Some("adj")
                        && (l.get("a").and_then(DataVal::as_i64) == Some(node_num)
                            || l.get("b").and_then(DataVal::as_i64) == Some(node_num))
                });
                if !has_adj {
                    orphan_adj_mod.push(format!("{id} node {node_num}"));
                }
            }
        }
    }

    assert!(total_adj >= 40, "expected live adj links, got {total_adj}");
    assert!(
        dead_adj.is_empty(),
        "found dead adj links with neither endpoint adj_mod: {dead_adj:?}"
    );
    assert!(
        orphan_adj_mod.is_empty(),
        "found orphan adj_mod nodes with no adj link: {orphan_adj_mod:?}"
    );
}

#[test]
fn t005_partial_fill_blocks_negative_node_cherry_picking_and_caps_plain_slots() {
    let e = env().expect("env");
    // Real `boi_thuy` diagram: N1 `?` gate (hp<=0.5), N2 `+` (+30% damage_pct),
    // N3 `-` (+25% art_cost_pct), link feed 3->1 (2.0s). open_n = 3.
    let rec = diagram_record_json(&e.gd, "boi_thuy");

    let base_prof = || Profile {
        id: "cherry_test".to_owned(),
        realm: 1,
        reserved: 0.0,
        arts: vec![
            mk_art(&e.k, "a1", 2.0, "fire", &["sword"]),
            mk_art(&e.k, "a2", 2.0, "fire", &["sword"]),
            mk_art(&e.k, "a3", 2.0, "fire", &["sword"]),
            mk_art(&e.k, "a4", 2.0, "fire", &["sword"]),
            mk_free_talisman(&e.k, "free_tal"),
        ],
        ..Profile::default()
    };

    // (a) Cherry-picking attempt: fill N1 (?) and N2 (+30% dmg), leave N3 (-) EMPTY!
    let mut p_cheat = base_prof();
    let pay_cheat = json!({
        "record": rec,
        "level": 1,
        "slots": 4,
        "eff": 0.0,
        "s": 1.0,
        "share": 1.0,
        "laid": true,
        "placement": ["a1", "a2", ""]
    });
    apply_diagram_payload_to_profile(&e.k, &e.lib, &mut p_cheat, &pay_cheat)
        .expect("apply cheat payload");

    let a2_cheat = p_cheat
        .arts
        .iter()
        .find(|a| a.base.id == "a2")
        .expect("a2 placed");
    assert!(
        (a2_cheat.base.m_mult - 1.0).abs() < 1e-9,
        "N2 `+` bonus must NOT activate when open `-` node N3 is empty (got m_mult={})",
        a2_cheat.base.m_mult
    );
    assert!(
        p_cheat.feeds.is_empty(),
        "feeds must NOT activate while open `-` penalty node is empty"
    );
    // Rule 3/5 plain-slot budget: slots=4, open_n=3 -> only 1 regular plain slot survives (`a3`),
    // `a4` cannot dodge slot budget; free-slot talisman (`free_tal`) stays outside pool.
    let reg_ids: Vec<&str> = p_cheat
        .arts
        .iter()
        .filter(|a| !a.base.talisman_free_slot)
        .map(|a| a.base.id.as_str())
        .collect();
    assert_eq!(
        reg_ids,
        vec!["a1", "a2", "a3"],
        "empty diagram node still consumes slot budget; a4 must not survive as an extra plain slot"
    );
    assert!(
        p_cheat.arts.iter().any(|a| a.base.id == "free_tal"),
        "free-slot talisman must remain outside regular slot budget"
    );

    // (b) Honest full placement: fill N1 (?), N2 (+30% dmg), AND N3 (- +25% cost)!
    let mut p_honest = base_prof();
    let pay_honest = json!({
        "record": rec,
        "level": 1,
        "slots": 4,
        "eff": 0.0,
        "s": 1.0,
        "share": 1.0,
        "laid": true,
        "placement": ["a1", "a2", "a3"]
    });
    apply_diagram_payload_to_profile(&e.k, &e.lib, &mut p_honest, &pay_honest)
        .expect("apply honest payload");
    let a2_ok = p_honest
        .arts
        .iter()
        .find(|a| a.base.id == "a2")
        .expect("a2");
    let a3_ok = p_honest
        .arts
        .iter()
        .find(|a| a.base.id == "a3")
        .expect("a3");
    assert!(
        (a2_ok.base.m_mult - 1.30).abs() < 1e-9,
        "N2 `+30%` damage must activate once `-` node N3 is filled (got {})",
        a2_ok.base.m_mult
    );
    assert!(
        (a3_ok.base.node_cost_pct - 25.0).abs() < 1e-9,
        "N3 `-` penalty (+25% art_cost_pct) must apply to a3 (got {})",
        a3_ok.base.node_cost_pct
    );
    assert_eq!(p_honest.feeds.len(), 1, "feed 3->1 must activate");
    assert!(
        p_honest.arts.iter().any(|a| a.base.id == "a4"),
        "a4 occupies the 1 legitimate plain slot (slots=4 - open_n=3)"
    );
}

#[test]
fn t005_empty_open_negative_nodes_count_toward_slot_occupancy() {
    let e = env().expect("env");
    // Real `van_tuong` at level 1 has 6 open nodes: N1 (+) and N2..N6 (5 `-` penalty nodes).
    let rec = diagram_record_json(&e.gd, "van_tuong");
    let mut p = Profile {
        id: "r0_van_tuong".to_owned(),
        realm: 0,
        reserved: 0.05,
        arts: vec![
            mk_art(&e.k, "a1", 2.0, "fire", &["sword"]),
            mk_art(&e.k, "a2", 2.0, "fire", &["sword"]),
            mk_art(&e.k, "a3", 2.0, "fire", &["sword"]),
        ],
        ..Profile::default()
    };
    let pay = json!({
        "record": rec,
        "level": 1,
        "slots": 3,
        "eff": 0.0,
        "s": 1.0,
        "share": 1.0,
        "laid": true,
        "placement": ["a1", "", "", "", "", "", ""]
    });
    apply_diagram_payload_to_profile(&e.k, &e.lib, &mut p, &pay).expect("apply van_tuong");
    assert!(
        !p.formation_standing,
        "1 placed + 5 empty open `-` nodes = 6 > slots(3) must reject diagram cleanly"
    );
    assert!(
        (p.reserved - 0.05).abs() < 1e-9,
        "reserved must stay unchanged"
    );
    assert!(
        (p.arts[0].base.m_mult - 1.0).abs() < 1e-9,
        "a1 must not receive keystone bonus"
    );
}

#[test]
fn t005_diagram_tag_aliasing_element_matching_van_thu_and_soul_scaling() {
    let e = env().expect("env");

    // 1. Aliased scope & adj_mod:
    //    - N1: scope ["sword"] -> matched by `sabre`-tagged art
    //    - N2: scope ["heavy"] -> matched by cd=5.5s art WITHOUT "heavy" tag
    //    - N3: scope ["water"] -> matched by element="water" art WITHOUT "water" tag
    //    - N4: scope ["metal"] -> matched by element="metal" art WITHOUT "metal" tag
    //    - N5: scope ["lightning"] -> matched by element="thunder" art WITHOUT "lightning" tag
    //    - N6: adj_mod tag="sword" linked to N1 (sabre) & tag="cold" tested on N7 (element="ice")
    let diag_alias = json!({
        "id": "synth_alias",
        "reserve_share": 0.0,
        "nodes": [
            { "unlock": 1, "polarity": "+", "rule": { "type": "mod", "key": "damage_pct", "value": 20.0, "scope": ["sword"] } },
            { "unlock": 1, "polarity": "+", "rule": { "type": "mod", "key": "damage_pct", "value": 25.0, "scope": ["heavy"] } },
            { "unlock": 1, "polarity": "+", "rule": { "type": "mod", "key": "damage_pct", "value": 15.0, "scope": ["water"] } },
            { "unlock": 1, "polarity": "+", "rule": { "type": "mod", "key": "damage_pct", "value": 18.0, "scope": ["metal"] } },
            { "unlock": 1, "polarity": "+", "rule": { "type": "mod", "key": "damage_pct", "value": 22.0, "scope": ["lightning"] } },
            { "unlock": 1, "polarity": "+", "rule": { "type": "adj_mod", "key": "damage_pct", "value": 30.0, "tag": "sword" } },
            { "unlock": 1, "polarity": "+", "rule": { "type": "adj_mod", "key": "art_speed_pct", "value": 16.0, "tag": "cold" } }
        ],
        "links": [
            { "kind": "adj", "unlock": 1, "a": 1, "b": 6 },
            { "kind": "adj", "unlock": 1, "a": 6, "b": 7 }
        ]
    });

    let mut soul_art = mk_art(&e.k, "soul_cold", 2.0, "ice", &["soul"]);
    soul_art.base.c = 0.0;
    soul_art.base.soul_pct = 0.10;
    rebuild_art_ctx(&mut soul_art, &e.k);

    let mut p = Profile {
        id: "alias_tester".to_owned(),
        realm: 4,
        arts: vec![
            mk_art(&e.k, "sabre_only", 2.0, "fire", &["sabre"]),
            mk_art(&e.k, "slow_cd55", 5.5, "earth", &["strike"]),
            mk_art(&e.k, "water_untagged", 2.0, "water", &["wave"]),
            mk_art(&e.k, "metal_untagged", 2.0, "metal", &["ward"]),
            mk_art(&e.k, "thunder_untagged", 2.0, "thunder", &["peal"]),
            soul_art,
            mk_art(&e.k, "adj_receiver", 2.0, "wood", &["strike"]),
        ],
        ..Profile::default()
    };
    let pay = json!({
        "record": diag_alias,
        "level": 1,
        "slots": 7,
        "eff": 0.0,
        "s": 1.0,
        "share": 1.0,
        "laid": true,
        "placement": [
            "sabre_only",
            "slow_cd55",
            "water_untagged",
            "metal_untagged",
            "thunder_untagged",
            "soul_cold",
            "adj_receiver"
        ]
    });
    apply_diagram_payload_to_profile(&e.k, &e.lib, &mut p, &pay).expect("apply alias diag");

    let by_id = |id: &str| p.arts.iter().find(|a| a.base.id == id).expect(id);
    assert!(
        (by_id("sabre_only").base.m_mult - 1.20).abs() < 1e-9,
        "sabre must match sword scope"
    );
    assert!(
        (by_id("slow_cd55").base.m_mult - 1.25).abs() < 1e-9,
        "cd>=5.0s must match heavy scope"
    );
    assert!(
        (by_id("water_untagged").base.m_mult - 1.15).abs() < 1e-9,
        "element=water must match water scope"
    );
    assert!(
        (by_id("metal_untagged").base.m_mult - 1.18).abs() < 1e-9,
        "element=metal must match metal scope"
    );
    assert!(
        (by_id("thunder_untagged").base.m_mult - 1.22).abs() < 1e-9,
        "element=thunder must match lightning scope"
    );
    assert!(
        (by_id("soul_cold").base.m_mult - 1.30).abs() < 1e-9,
        "adj_mod(sword) must match adjacent sabre"
    );
    assert!(
        (by_id("soul_cold").base.soul_pct - 0.13).abs() < 1e-9,
        "damage_pct must also scale soul_pct"
    );
    assert!(
        (by_id("adj_receiver").base.node_speed_pct - 16.0).abs() < 1e-9,
        "adj_mod(cold) must match adjacent element=ice art"
    );

    // 2. Real `van_thu` diagram: beast node 2 (`adj_mod` tag="summon" +12% damage_pct)
    //    must activate when Node 1 holds a "summon" art via the newly wired `adj` link (2, 1)!
    let van_thu_rec = diagram_record_json(&e.gd, "van_thu");
    let mut p_vt = Profile {
        id: "van_thu_tester".to_owned(),
        realm: 3,
        arts: vec![
            mk_art(&e.k, "throne_summon", 3.0, "wood", &["summon"]),
            mk_art(&e.k, "beast_strike", 2.0, "wood", &["beast"]),
        ],
        ..Profile::default()
    };
    let pay_vt = json!({
        "record": van_thu_rec,
        "level": 1,
        "slots": 6,
        "eff": 0.0,
        "s": 1.0,
        "share": 1.0,
        "laid": true,
        "placement": ["throne_summon", "beast_strike", "", "", "", ""]
    });
    apply_diagram_payload_to_profile(&e.k, &e.lib, &mut p_vt, &pay_vt).expect("apply van_thu");
    let beast = p_vt
        .arts
        .iter()
        .find(|a| a.base.id == "beast_strike")
        .expect("beast_strike");
    assert!(
        (beast.base.m_mult - 1.12).abs() < 1e-9,
        "van_thu node 2 adj_mod(summon) must activate via wired adj link (2,1), got {}",
        beast.base.m_mult
    );
}

#[test]
fn t005_escape_arts_lantern_out_and_lightning_step_open_channel_and_flee() {
    let e = env().expect("env");
    let k_arc = Arc::new(e.k.clone());

    for aid in ["lantern-out", "lightning-step"] {
        let lib_art = e
            .lib
            .arts
            .get(aid)
            .unwrap_or_else(|| panic!("missing {aid}"));
        assert!(
            (lib_art.art.base.escape - 0.55).abs() < 1e-9,
            "{aid} must compile with escape=0.55, got {}",
            lib_art.art.base.escape
        );

        let build_a = json!({
            "name": format!("esc_{aid}"),
            "realm": 1,
            "layers": [10, 0, 0, 0, 0],
            "n_body": 10.0,
            "n_qi": 10.0,
            "arts": [{"lib": aid}],
            "effects": [{
                "id": "sure_esc_test",
                "on": "always",
                "do": [{"mod": {"escape_sure": 1.0}}]
            }]
        });
        let build_b = json!({
            "name": "slow_foe",
            "realm": 1,
            "layers": [1, 0, 0, 0, 0],
            "n_body": 20.0,
            "n_qi": 10.0,
            "arts": []
        });
        let pa = compile_build_json(&e.k, &e.lib, &build_a).expect("compile A");
        let pb = compile_build_json(&e.k, &e.lib, &build_b).expect("compile B");

        // Above 30% HP once ready: guard holds escape art back.
        let mut f_high = Fight::new_arc(Arc::clone(&k_arc));
        let opt = FightOptions {
            fixed_order: true,
            log_enabled: true,
            track_telemetry: false,
            setup: Setup::default(),
        };
        f_high.init(&pa, &pb, 7, &opt);
        f_high.t = f_high.side(0).ready[0];
        f_high.act(0);
        assert_eq!(
            f_high.side(0).channel_until,
            -1,
            "{aid} must not open escape channel while hp_share > 0.30"
        );

        // At 25% HP once ready: escape art fires, opens escape_channel_ms, and flees when channel completes!
        let low_opt = FightOptions {
            fixed_order: true,
            log_enabled: true,
            track_telemetry: false,
            setup: Setup {
                start_health_share: 0.25,
                ..Setup::default()
            },
        };
        let mut f_low = Fight::new_arc(Arc::clone(&k_arc));
        f_low.init(&pa, &pb, 7, &low_opt);
        f_low.t = f_low.side(0).ready[0];
        f_low.act(0);
        assert!(
            f_low.side(0).channel_until >= 0,
            "{aid} must open escape channel when hp_share <= 0.30"
        );
        assert!(
            (f_low.side(0).channel_e - 0.55).abs() < 1e-9,
            "{aid} channel_e must equal 0.55"
        );
        let res = run_fight(&pa, &pb, &e.k, 7, &low_opt);
        assert_eq!(res.ending, 2, "{aid} must end fight by flight (ending=2)");
        assert!(res.a_end.fled, "{aid} side A must be marked fled");
        assert!(
            res.log
                .iter()
                .any(|r| r.kind == LogKind::Escape && r.name == "fled"),
            "{aid} must log Escape(fled)"
        );
    }
}

#[test]
fn t005_five_curse_cleanse_arts_remove_guarded_curses() {
    let e = env().expect("env");
    let k_arc = Arc::new(e.k.clone());

    let cases: [(&str, &str, Option<&str>); 5] = [
        ("quench", "sealed_meridian", None),
        ("ash-of-the-effigy", "silence", Some("fire")),
        ("bell-of-waking", "slackened_soul", None),
        ("shedding-bark", "stagnation", None),
        ("sweeping-the-floor", "silence", Some("wind")),
    ];

    for (aid, status_name, silence_tag) in cases {
        let sid =
            e.k.status
                .iter()
                .position(|s| s.name == status_name)
                .unwrap_or_else(|| panic!("status {status_name} missing")) as i32;

        let build_a = json!({
            "name": format!("cln_{aid}"),
            "realm": 1,
            "layers": [10, 0, 0, 0, 0],
            "n_body": 10.0,
            "n_qi": 10.0,
            "arts": [{"lib": aid}]
        });
        let build_b = json!({
            "name": "dummy_b",
            "realm": 1,
            "layers": [1, 0, 0, 0, 0],
            "n_body": 10.0,
            "n_qi": 10.0,
            "arts": []
        });
        let pa = compile_build_json(&e.k, &e.lib, &build_a).expect("compile A");
        let pb = compile_build_json(&e.k, &e.lib, &build_b).expect("compile B");
        let opt = FightOptions {
            fixed_order: true,
            log_enabled: true,
            track_telemetry: false,
            setup: Setup::default(),
        };

        // 1. Without curse: guard blocks wasteful cast once ready.
        let mut f_clean = Fight::new_arc(Arc::clone(&k_arc));
        f_clean.init(&pa, &pb, 11, &opt);
        f_clean.t = f_clean.side(0).ready[0];
        f_clean.act(0);
        assert_eq!(
            f_clean.side(0).fired[0],
            0,
            "{aid} must not fire when not bearing {status_name}"
        );

        // 2. With guarded curse active: art fires AND removes the curse!
        let mut f_cursed = Fight::new_arc(Arc::clone(&k_arc));
        f_cursed.init(&pa, &pb, 11, &opt);
        f_cursed.t = f_cursed.side(0).ready[0];
        let tag_id = silence_tag.map_or(TAG_NONE, |t| e.k.intern_tag(t));
        let spec = StatusSpec {
            sid,
            stacks: 1.0,
            dur: 10.0,
            chance: 1.0,
            tag: tag_id,
            has_tag: tag_id != TAG_NONE,
            ..StatusSpec::default()
        };
        f_cursed.apply_status(1, 0, &spec, false);
        assert!(
            f_cursed.side(0).st(sid) >= 1.0,
            "precondition: {status_name} applied to side 0"
        );
        f_cursed.act(0);
        assert_eq!(
            f_cursed.side(0).fired[0],
            1,
            "{aid} must fire while bearing {status_name}"
        );
        assert!(
            f_cursed.side(0).st(sid) <= 0.0,
            "{aid} must actually cleanse {status_name} (remaining={})",
            f_cursed.side(0).st(sid)
        );
    }
}

#[test]
fn t005_utility_support_arts_default_guards_prevent_wasteful_casts() {
    let e = env().expect("env");
    let k_arc = Arc::new(e.k.clone());
    let opt = FightOptions {
        fixed_order: true,
        log_enabled: false,
        track_telemetry: false,
        setup: Setup::default(),
    };
    let dummy_b = compile_build_json(
        &e.k,
        &e.lib,
        &json!({
            "name": "dummy",
            "realm": 1,
            "layers": [1, 0, 0, 0, 0],
            "n_body": 10.0,
            "n_qi": 10.0,
            "arts": []
        }),
    )
    .expect("compile B");

    let mk_single = |aid: &str| {
        compile_build_json(
            &e.k,
            &e.lib,
            &json!({
                "name": format!("u_{aid}"),
                "realm": 1,
                "layers": [10, 0, 0, 0, 0],
                "n_body": 10.0,
                "n_qi": 10.0,
                "arts": [{"lib": aid}]
            }),
        )
        .unwrap_or_else(|err| panic!("compile {aid}: {err}"))
    };

    // 1. Pure cleanse (`scatter-gale`): idle when clean, fires & cleanses when debuffed.
    let pa_cln = mk_single("scatter-gale");
    let mut f = Fight::new_arc(Arc::clone(&k_arc));
    f.init(&pa_cln, &dummy_b, 1, &opt);
    f.t = f.side(0).ready[0];
    f.act(0);
    assert_eq!(f.side(0).fired[0], 0, "scatter-gale must wait while clean");
    f.add_stacks(sim_combat::engine::statuses::AddStacksArgs {
        src_idx: 1,
        target_idx: 0,
        el: e.k.el_fire,
        n: 2.0,
        dur: 8.0,
        is_buff: false,
        mark: TAG_NONE,
        is_companion: false,
    });
    f.act(0);
    assert_eq!(
        f.side(0).fired[0],
        1,
        "scatter-gale must fire once debuffed"
    );
    assert!(
        f.side(0).debuffs.is_empty(),
        "scatter-gale must cleanse debuffs"
    );

    // 2. Pure qi_restore (`sheathe-and-breathe`, `marrow-to-dew`): idle at 100% Qi, fires at 70% Qi.
    for aid in ["sheathe-and-breathe", "marrow-to-dew"] {
        let pa_qi = mk_single(aid);
        let mut f_qi = Fight::new_arc(Arc::clone(&k_arc));
        f_qi.init(&pa_qi, &dummy_b, 1, &opt);
        f_qi.t = f_qi.side(0).ready[0];
        f_qi.act(0);
        assert_eq!(f_qi.side(0).fired[0], 0, "{aid} must not fire at 100% Qi");
        let q_max = f_qi.qi_max(0);
        f_qi.side_mut(0).qi = 0.70 * q_max;
        let qi_before = f_qi.side(0).qi;
        f_qi.act(0);
        assert_eq!(f_qi.side(0).fired[0], 1, "{aid} must fire when Qi <= 85%");
        assert!(
            f_qi.side(0).qi > qi_before,
            "{aid} must restore Qi (before={qi_before}, after={})",
            f_qi.side(0).qi
        );
    }

    // 3. Pure heal (`brook-rinse`, `apricot-second-spring`): idle at 100% HP, fires at 70% HP.
    for aid in ["brook-rinse", "apricot-second-spring"] {
        let pa_h = mk_single(aid);
        let mut f_h = Fight::new_arc(Arc::clone(&k_arc));
        f_h.init(&pa_h, &dummy_b, 1, &opt);
        f_h.t = f_h.side(0).ready[0];
        f_h.act(0);
        assert_eq!(f_h.side(0).fired[0], 0, "{aid} must not fire at 100% HP");
        let hp_max = f_h.side(0).hp_max;
        f_h.side_mut(0).hp = 0.70 * hp_max;
        f_h.act(0);
        assert_eq!(f_h.side(0).fired[0], 1, "{aid} must fire at 70% HP");
        assert!(f_h.side(0).healed > 0.0, "{aid} must heal");
    }

    // 4. Heal + Cleanse (`morning-dew`): idle at full HP + clean; fires if debuffed even at full HP!
    let pa_md = mk_single("morning-dew");
    let mut f_md = Fight::new_arc(Arc::clone(&k_arc));
    f_md.init(&pa_md, &dummy_b, 1, &opt);
    f_md.t = f_md.side(0).ready[0];
    f_md.act(0);
    assert_eq!(
        f_md.side(0).fired[0],
        0,
        "morning-dew must not fire at 100% HP & 0 debuffs"
    );
    f_md.add_stacks(sim_combat::engine::statuses::AddStacksArgs {
        src_idx: 1,
        target_idx: 0,
        el: e.k.el_wood,
        n: 1.0,
        dur: 8.0,
        is_buff: false,
        mark: TAG_NONE,
        is_companion: false,
    });
    f_md.act(0);
    assert_eq!(
        f_md.side(0).fired[0],
        1,
        "morning-dew must fire at 100% HP when cleansable debuff is present"
    );

    // 5. Defensive/overflow art (`brimming-cup`) stays unblocked at 100% Qi (preserves overflow build!).
    let pa_bc = mk_single("brimming-cup");
    let res_bc = run_fight(&pa_bc, &dummy_b, &e.k, 1, &opt);
    assert!(
        res_bc.t_ms > 0,
        "brimming-cup overflow build runs cleanly without artificial Qi guard"
    );

    // 6. T005-P2-01: `whistle-home` companion rally stays unblocked at 100% HP & 0 curses.
    let pa_wh = mk_single("whistle-home");
    let mut f_wh = Fight::new_arc(Arc::clone(&k_arc));
    f_wh.init(&pa_wh, &dummy_b, 1, &opt);
    f_wh.t = f_wh.side(0).ready[0];
    f_wh.act(0);
    assert_eq!(
        f_wh.side(0).fired[0],
        1,
        "whistle-home must fire at 100% HP to grant companion speed/resist rally"
    );

    // 7. T005-P2-01: `shake-off-the-ash` waits on non-Fire debuffs and fires on Fire debuffs.
    let pa_sa = mk_single("shake-off-the-ash");
    let mut f_sa = Fight::new_arc(Arc::clone(&k_arc));
    f_sa.init(&pa_sa, &dummy_b, 1, &opt);
    f_sa.t = f_sa.side(0).ready[0];
    f_sa.add_stacks(sim_combat::engine::statuses::AddStacksArgs {
        src_idx: 1,
        target_idx: 0,
        el: e.k.el_wood,
        n: 2.0,
        dur: 8.0,
        is_buff: false,
        mark: TAG_NONE,
        is_companion: false,
    });
    f_sa.act(0);
    assert_eq!(
        f_sa.side(0).fired[0],
        0,
        "shake-off-the-ash must NOT fire at 100% HP for a non-Fire debuff"
    );
    f_sa.add_stacks(sim_combat::engine::statuses::AddStacksArgs {
        src_idx: 1,
        target_idx: 0,
        el: e.k.el_fire,
        n: 1.0,
        dur: 8.0,
        is_buff: false,
        mark: TAG_NONE,
        is_companion: false,
    });
    f_sa.act(0);
    assert_eq!(
        f_sa.side(0).fired[0],
        1,
        "shake-off-the-ash must fire at 100% HP when Fire Burn debuff is present"
    );

    // 8. T005-P2-03: `quench` also cleanses `sealed_qi` alongside `sealed_meridian`.
    let sid_sm =
        e.k.status
            .iter()
            .position(|s| s.name == "sealed_meridian")
            .expect("sealed_meridian") as i32;
    let sid_sq =
        e.k.status
            .iter()
            .position(|s| s.name == "sealed_qi")
            .expect("sealed_qi") as i32;
    let pa_q = mk_single("quench");
    let mut f_q = Fight::new_arc(Arc::clone(&k_arc));
    f_q.init(&pa_q, &dummy_b, 1, &opt);
    f_q.t = f_q.side(0).ready[0];
    for sid in [sid_sm, sid_sq] {
        f_q.apply_status(
            1,
            0,
            &StatusSpec {
                sid,
                stacks: 1.0,
                dur: 10.0,
                chance: 1.0,
                ..StatusSpec::default()
            },
            false,
        );
    }
    f_q.act(0);
    assert_eq!(
        f_q.side(0).fired[0],
        1,
        "quench must fire on sealed_meridian"
    );
    assert!(
        f_q.side(0).st(sid_sm) <= 0.0 && f_q.side(0).st(sid_sq) <= 0.0,
        "quench must cleanse both sealed_meridian and sealed_qi"
    );
}

#[test]
fn t005_empty_cleared_and_pb_only_placements_preserve_arts_and_slot_cap() {
    let e = env().expect("env");
    let tam_tai = diagram_record_json(&e.gd, "tam_tai");
    let ngu_hanh = diagram_record_json(&e.gd, "ngu_hanh");

    let mk_profile = || Profile {
        id: "rc_w3r1_01".to_owned(),
        realm: 0,
        reserved: 0.05,
        arts: vec![
            mk_art(&e.k, "a1", 2.0, "fire", &["sword"]),
            mk_art(&e.k, "a2", 2.0, "fire", &["sword"]),
            mk_art(&e.k, "a3", 2.0, "fire", &["sword"]),
        ],
        phu_bao: PhuBaoDef {
            present: true,
            id: "pb_seal".to_owned(),
            id_hash: fnv1a_64_nz("pb_seal"),
            armed: true,
            uses_per_fight: 1,
            ready_cd_ms: 4000,
            tags: vec![e.k.intern_tag("fire")],
            ..PhuBaoDef::default()
        },
        ..Profile::default()
    };

    // (a) `tam_tai` L1 (`open_n = 3`), `slots = 3`, `placement: []` -> no-op, keeps all 3 arts.
    let mut pa = mk_profile();
    let pay_a = json!({
        "record": tam_tai,
        "level": 1,
        "slots": 3,
        "eff": 0.0,
        "s": 1.0,
        "share": 1.0,
        "laid": true,
        "placement": []
    });
    apply_diagram_payload_to_profile(&e.k, &e.lib, &mut pa, &pay_a).expect("apply empty");
    assert!(!pa.formation_standing, "empty placement must not stand");
    assert!((pa.reserved - 0.05).abs() < 1e-9, "reserved must stay 0.05");
    assert_eq!(pa.arts.len(), 3, "empty placement must preserve all 3 arts");

    // (b) `ngu_hanh` L1 (`open_n = 5`, 0 open `-`), `slots = 3`, `placement: [""]` -> no-op.
    let mut pb = mk_profile();
    let pay_b = json!({
        "record": ngu_hanh,
        "level": 1,
        "slots": 3,
        "eff": 0.0,
        "s": 1.0,
        "share": 1.0,
        "laid": true,
        "placement": [""]
    });
    apply_diagram_payload_to_profile(&e.k, &e.lib, &mut pb, &pay_b).expect("apply cleared");
    assert!(!pb.formation_standing, "cleared placement must not stand");
    assert!((pb.reserved - 0.05).abs() < 1e-9, "reserved must stay 0.05");
    assert_eq!(
        pb.arts.len(),
        3,
        "cleared placement must preserve all 3 arts"
    );

    // (c) `ngu_hanh` L1 (`open_n = 5`), `slots = 3`, lone Phù Bảo -> occ = open_n = 5 > 3 -> rejected.
    let mut pc = mk_profile();
    let pay_c = json!({
        "record": ngu_hanh,
        "level": 1,
        "slots": 3,
        "eff": 0.0,
        "s": 1.0,
        "share": 1.0,
        "laid": true,
        "placement": ["pb_seal", "", "", "", ""]
    });
    apply_diagram_payload_to_profile(&e.k, &e.lib, &mut pc, &pay_c).expect("apply pb-only");
    assert!(
        !pc.formation_standing,
        "lone Phu Bao must enforce open_n(5) > slots(3)"
    );
    assert!((pc.reserved - 0.05).abs() < 1e-9, "reserved must stay 0.05");
    assert_eq!(
        pc.arts.len(),
        3,
        "lone Phu Bao rejection must preserve all 3 arts"
    );

    // (d) `tam_tai` with `level: 0` (`open_n = 0`), `slots = 3`, `placement: ["a1"]` -> no-op.
    let mut pd = mk_profile();
    let pay_d = json!({
        "record": tam_tai,
        "level": 0,
        "slots": 3,
        "eff": 0.0,
        "s": 1.0,
        "share": 1.0,
        "laid": true,
        "placement": ["a1"]
    });
    apply_diagram_payload_to_profile(&e.k, &e.lib, &mut pd, &pay_d).expect("apply level 0");
    assert!(!pd.formation_standing, "open_n == 0 must not stand");
    assert!((pd.reserved - 0.05).abs() < 1e-9, "reserved must stay 0.05");
    assert_eq!(pd.arts.len(), 3, "open_n == 0 must preserve all 3 arts");
}

#[test]
fn t005_multistep_diagram_propagation_locked_neg_nodes_and_pb_dtype() {
    let e = env().expect("env");

    // 1. Multi-step `art.steps` inherits `damage_pct`, `art_speed_pct`, and `art_cost_pct`,
    //    and `pb_matches_diagram_tag` matches `part.dtype` (`cold`).
    let diag = json!({
        "id": "synth_step_pb",
        "reserve_share": 0.0,
        "nodes": [
            { "unlock": 1, "polarity": "+", "rule": { "type": "mod", "key": "damage_pct", "value": 20.0, "scope": [] } },
            { "unlock": 1, "polarity": "+", "rule": { "type": "adj_mod", "key": "art_speed_pct", "value": 15.0, "tag": "cold" } },
            { "unlock": 1, "polarity": "-", "rule": { "type": "mod", "key": "art_cost_pct", "value": 20.0, "scope": ["cold"] } }
        ],
        "links": [
            { "kind": "adj", "unlock": 1, "a": 2, "b": 3 }
        ]
    });
    let mut step_art = mk_art(&e.k, "multi_a", 3.0, "fire", &["sword"]);
    let step2 = mk_art(&e.k, "multi_a", 3.0, "fire", &["sword"]);
    step_art.steps.push(ArtStepDef {
        art: Some(Box::new(step2)),
        ..ArtStepDef::default()
    });
    let mut p = Profile {
        id: "step_pb_test".to_owned(),
        realm: 2,
        arts: vec![step_art, mk_art(&e.k, "adj_b", 2.0, "earth", &["strike"])],
        phu_bao: PhuBaoDef {
            present: true,
            id: "pb_cold_dt".to_owned(),
            id_hash: fnv1a_64_nz("pb_cold_dt"),
            armed: true,
            uses_per_fight: 1,
            ready_cd_ms: 4000,
            parts: vec![PhuBaoPart {
                share: 1.0,
                dtype: e.k.dt_cold,
                element: 0,
            }],
            ..PhuBaoDef::default()
        },
        ..Profile::default()
    };
    let pay = json!({
        "record": diag,
        "level": 1,
        "slots": 4,
        "eff": 0.0,
        "s": 1.0,
        "share": 1.0,
        "laid": true,
        "placement": ["multi_a", "adj_b", "pb_cold_dt"]
    });
    apply_diagram_payload_to_profile(&e.k, &e.lib, &mut p, &pay).expect("apply step+pb");
    let ma = p
        .arts
        .iter()
        .find(|a| a.base.id == "multi_a")
        .expect("multi_a");
    assert!((ma.base.m_mult - 1.20).abs() < 1e-9);
    let sub = ma.steps[0].art.as_deref().expect("step 2");
    assert!(
        (sub.base.m_mult - 1.20).abs() < 1e-9,
        "multi-step sub-art must inherit diagram damage_pct"
    );
    let ab = p.arts.iter().find(|a| a.base.id == "adj_b").expect("adj_b");
    assert!(
        (ab.base.node_speed_pct - 15.0).abs() < 1e-9,
        "adj_mod(cold) must match adjacent Phu Bao via part.dtype == dt_cold"
    );
    assert_eq!(
        p.phu_bao.ready_cd_ms, 4800,
        "Phu Bao scope [cold] must match part.dtype == dt_cold and apply +20% cost->cd penalty"
    );

    // 2. Locked `-` node (`unlock > level`) in real `truong_xa` (N4 `-` unlocks at level 3):
    //    at level 1, N4 is locked so N1..N3 `+` nodes MUST activate cleanly!
    let tx_rec = diagram_record_json(&e.gd, "truong_xa");
    let mut p_tx = Profile {
        id: "locked_neg".to_owned(),
        realm: 0,
        arts: vec![
            mk_art(&e.k, "t1", 2.0, "fire", &["sword"]),
            mk_art(&e.k, "t2", 2.0, "fire", &["sword"]),
            mk_art(&e.k, "t3", 2.0, "fire", &["sword"]),
        ],
        ..Profile::default()
    };
    let pay_tx = json!({
        "record": tx_rec,
        "level": 1,
        "slots": 3,
        "eff": 0.0,
        "s": 1.0,
        "share": 1.0,
        "laid": true,
        "placement": ["t1", "t2", "t3", ""]
    });
    apply_diagram_payload_to_profile(&e.k, &e.lib, &mut p_tx, &pay_tx).expect("apply truong_xa L1");
    assert!(
        p_tx.formation_standing,
        "locked `-` node (unlock=3 > level=1) must not block level-1 activation"
    );
    let has_pos_bonus = p_tx.arts.iter().any(|a| {
        a.base.m_mult > 1.0 + 1e-9 || a.base.node_speed_pct > 1e-9 || a.base.node_cost_pct < -1e-9
    });
    assert!(
        has_pos_bonus,
        "level-1 truong_xa `+` nodes must activate while level-3 `-` node is locked"
    );
}
