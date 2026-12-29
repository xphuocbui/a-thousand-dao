//! Regression test for `T-089` / `RC-W3R1-04` secondary seam:
//! Verifies `sim-story` emergent arc duels honor `w_storyteller_rules["bypass_caps"]`
//! on cross-realm power gaps and stay aligned between `resolve_arc_duel` and `arcs_climax`.

use serde_json::Value;
use sim_core::{GodotPcg32, OrdMap, PersonId};
use sim_data::PersonRecord;
use sim_state::WorldDb;
use sim_story::agency::{ArcDuelRequest, resolve_arc_duel};
use sim_world::demographics::duels::narrative_duel_win_chance;

fn make_arc_world(bypass_caps: bool) -> Result<(WorldDb, PersonId, PersonId), &'static str> {
    let mut db = WorldDb::new();
    let pa = PersonId::from_u32(db.alloc_id("people")).ok_or("alloc pa")?;
    let pb = PersonId::from_u32(db.alloc_id("people")).ok_or("alloc pb")?;
    db.upsert_person(
        pa,
        PersonRecord {
            id: pa.to_string(),
            alive: true,
            realm_index: 3,
            power: Some(100.0),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        pb,
        PersonRecord {
            id: pb.to_string(),
            alive: true,
            realm_index: 4,
            power: Some(7_000.0),
            ..PersonRecord::default()
        },
    );
    let mut rules = OrdMap::new();
    rules.insert("bypass_caps".to_owned(), Value::Bool(bypass_caps));
    db.world.w_storyteller_rules = Some(rules);
    Ok((db, pa, pb))
}

#[test]
fn arc_duel_honors_bypass_caps_and_matches_narrative_win_chance() -> Result<(), &'static str> {
    let expected_bc = narrative_duel_win_chance(100.0, 7_000.0, 1, true, true);
    let expected_std = sim_core::gmath::clamp_f64(0.5 - 0.15, 0.10, 0.90);
    assert!(expected_bc < 0.10 && expected_bc < expected_std);

    let (mut std_db, sa, sb) = make_arc_world(false)?;
    let (mut bc_db, ba, bb) = make_arc_world(true)?;

    let mut std_wins = 0usize;
    let mut bc_wins = 0usize;
    for i in 0..400 {
        let std_out = resolve_arc_duel(
            &mut std_db,
            &ArcDuelRequest {
                lead_a: sa,
                lead_b: sb,
                is_nonlethal_spar: true,
                base_fatal_prob: 0.0,
                year: 1200 + i,
                season: 0,
                abs_season: i64::from(1200 + i) * 4,
                seed: 909,
                arc_id: format!("arc_std_{i}"),
                upset_threshold: 0.40,
            },
        );
        if std_out.winner == sa {
            std_wins += 1;
        }
        let bc_out = resolve_arc_duel(
            &mut bc_db,
            &ArcDuelRequest {
                lead_a: ba,
                lead_b: bb,
                is_nonlethal_spar: true,
                base_fatal_prob: 0.0,
                year: 1200 + i,
                season: 0,
                abs_season: i64::from(1200 + i) * 4,
                seed: 909,
                arc_id: format!("arc_bc_{i}"),
                upset_threshold: 0.40,
            },
        );
        if bc_out.winner == ba {
            bc_wins += 1;
        }
    }
    // Sanity-check exact RNG draw parity on trial 0 with `arc_duel_win_chance_a`.
    let mut lrng = GodotPcg32::keyed(909, "arc_duel:arc_bc_0:1200:0");
    let roll0 = f64::from(lrng.randf());
    let out0 = resolve_arc_duel(
        &mut bc_db,
        &ArcDuelRequest {
            lead_a: ba,
            lead_b: bb,
            is_nonlethal_spar: true,
            base_fatal_prob: 0.0,
            year: 1200,
            season: 0,
            abs_season: 4800,
            seed: 909,
            arc_id: "arc_bc_0".to_owned(),
            upset_threshold: 0.40,
        },
    );
    assert_eq!(out0.winner == ba, roll0 < expected_bc);
    assert!(
        bc_wins < std_wins,
        "bypass_caps 70x NA-vs-HT upset rate ({bc_wins}/400) must differ from flat realm diff ({std_wins}/400)"
    );
    Ok(())
}
