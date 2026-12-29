//! Post-duel live updates for `own.life.*` stats (`T-006` / `RC-W2B-01`).

use serde_json::{Value, json};
use sim_core::PersonId;
use sim_rules::character::stat_sheet::StatSheet;
use sim_state::WorldDb;

use super::combat_settle::{ExecutedDuel, PlayerDuelSpec, apply_combat_life_cost};

fn get_f64_nonneg(p: &sim_data::PersonRecord, key: &str) -> f64 {
    p.extras
        .get(key)
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v >= 0.0)
        .unwrap_or(0.0)
}

fn is_demonic_person(p: &sim_data::PersonRecord) -> bool {
    let has_demon = |s: &str| s.to_ascii_lowercase().contains("demon");
    p.npc_traits.as_ref().is_some_and(|nt| {
        nt.personality
            .iter()
            .chain(nt.fate.iter())
            .chain(nt.path.iter())
            .chain(nt.health.iter())
            .any(|s| has_demon(s))
            || [
                nt.calling.as_deref(),
                nt.upbringing.as_deref(),
                nt.lifestyle.as_deref(),
            ]
            .into_iter()
            .flatten()
            .any(has_demon)
            || nt.gained.iter().any(|g| has_demon(&g.id))
            || nt.talent.iter().any(|t| has_demon(&t.id))
    })
}

fn active_kiep_trials_count(p: &sim_data::PersonRecord) -> f64 {
    let from_obj = |obj: &Value| -> usize {
        match obj.get("kiep_trials") {
            Some(Value::Array(arr)) => arr.len(),
            Some(Value::Object(map)) => map.len(),
            _ => 0,
        }
    };
    let n_prep = p
        .extras
        .get("fight_prep")
        .map_or(0, from_obj)
        .max(p.prep_choice_presets.as_ref().map_or(0, from_obj));
    n_prep as f64
}

/// Settles `win_streak`, `merit` (righteous victory), `blood_purity` (`< 30%` HP victory),
/// and `calamity_marks` (`kiep_trials` / `"Court Disaster"` / `"Every Calamity Makes You Stronger"`)
/// on real non-arena, non-spar duels (`!spec.pure_arena && spec.save_meters`).
pub(super) fn settle_duel_life_stats(
    db: &mut WorldDb,
    p_sheet: &StatSheet,
    spec: &PlayerDuelSpec<'_>,
    duel: &ExecutedDuel,
) {
    if spec.pure_arena || !spec.save_meters {
        return;
    }
    let held = p_sheet.held_effects();
    let holds = |name: &str| held.iter().any(|ef| ef == name);
    let has_hundred = holds("Hundred Battles Unbeaten");
    let has_court = holds("Court Disaster");
    let has_ten_k = holds("Ten Thousand Trials");
    let has_every_calamity = holds("Every Calamity Makes You Stronger");

    let (opp_realm, opp_wicked) = db
        .people
        .get(spec.opponent_pid)
        .map_or((0_i64, false), |o| {
            let kills = get_f64_nonneg(o, "kill_count");
            (o.realm_index, is_demonic_person(o) || kills >= 1.0)
        });

    let mut loss_lifespan_years = 0.0_f64;
    if let Some(p) = db.people.get_mut(spec.player_pid) {
        let cur_streak = get_f64_nonneg(p, "win_streak");
        let cur_marks = get_f64_nonneg(p, "calamity_marks");
        let mark_cap = if has_ten_k { 60.0 } else { 30.0 };

        if duel.player_won {
            p.extras
                .insert("win_streak".to_owned(), json!(cur_streak + 1.0));
            if opp_wicked {
                let cur_merit = get_f64_nonneg(p, "merit");
                let life_merit = get_f64_nonneg(p, "merit_lifetime").max(cur_merit);
                p.extras.insert("merit".to_owned(), json!(cur_merit + 10.0));
                p.extras
                    .insert("merit_lifetime".to_owned(), json!(life_merit + 10.0));
            }
            if duel.result.a_end.hp_max > 0.0
                && (duel.result.a_end.hp / duel.result.a_end.hp_max) < 0.30
            {
                let bp = get_f64_nonneg(p, "blood_purity");
                p.extras
                    .insert("blood_purity".to_owned(), json!((bp + 1.0).min(100.0)));
            }
            let trials = active_kiep_trials_count(p);
            if opp_realm >= p.realm_index && (trials > 0.0 || has_court) {
                let gain = trials.max(1.0);
                p.extras.insert(
                    "calamity_marks".to_owned(),
                    json!((cur_marks + gain).min(mark_cap)),
                );
            }
        } else {
            if has_hundred && cur_streak >= 10.0 {
                loss_lifespan_years = (cur_streak / 10.0).floor();
            }
            p.extras.insert("win_streak".to_owned(), json!(0.0));
            if has_every_calamity {
                p.extras.insert(
                    "calamity_marks".to_owned(),
                    json!((cur_marks - 6.0).max(0.0)),
                );
            }
        }
    }
    if loss_lifespan_years > 0.0 {
        apply_combat_life_cost(db, spec.player_pid, loss_lifespan_years);
    }
}

/// Increments `calamity_marks` after surviving a Heavenly Tribulation (`T-006` / `RC-W2B-01`).
pub fn grant_tribulation_calamity_marks(db: &mut WorldDb, pid: PersonId, held_effects: &[String]) {
    let holds = |name: &str| held_effects.iter().any(|ef| ef == name);
    let gain = if holds("Mark of Survival") { 2.0 } else { 1.0 };
    let cap = if holds("Ten Thousand Trials") {
        60.0
    } else {
        30.0
    };
    if let Some(p) = db.people.get_mut(pid) {
        let cur = get_f64_nonneg(p, "calamity_marks");
        p.extras
            .insert("calamity_marks".to_owned(), json!((cur + gain).min(cap)));
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use sim_combat::types::{FightResult, SideEnd};
    use sim_data::PersonRecord;

    fn mk_duel(player_won: bool, hp: f64, hp_max: f64) -> ExecutedDuel {
        let a_end = SideEnd {
            hp,
            hp_max,
            ..SideEnd::default()
        };
        let result = FightResult {
            winner: if player_won { 0 } else { 1 },
            a_end,
            ..FightResult::default()
        };
        ExecutedDuel {
            player_won,
            result,
            player_diagram_always: false,
            opponent_diagram_always: false,
            seed: 1,
        }
    }

    #[test]
    fn rc_w2b_01_blood_purity_increments_only_on_sub_30pct_hp_victory() {
        let ppid = PersonId::from_u32(1).expect("pid");
        let opid = PersonId::from_u32(2).expect("oid");
        let mut db = WorldDb::default();
        db.upsert_person(
            ppid,
            PersonRecord {
                id: ppid.to_string(),
                alive: true,
                is_player: true,
                realm_index: 2,
                ..PersonRecord::default()
            },
        );
        db.upsert_person(
            opid,
            PersonRecord {
                id: opid.to_string(),
                alive: true,
                realm_index: 2,
                ..PersonRecord::default()
            },
        );
        let spec = PlayerDuelSpec {
            player_pid: ppid,
            opponent_pid: opid,
            situation: "foreseen",
            no_heal: false,
            pure_arena: false,
            save_meters: true,
            mark_fight_end_hook: false,
            seed_tag: "provoke_duel",
            ground_tags: &[],
        };
        let gd = sim_data::GameData::default();
        use super::super::combat_settle::settle_executed_duel;
        use crate::views::fight::{CompileGraphs, person_to_sim_build_full};
        let compiled_bp = |db: &WorldDb| {
            let p = db.people.get(ppid).expect("player");
            person_to_sim_build_full(p, db, &gd, CompileGraphs::default())["life"]["blood_purity"]
                .clone()
        };

        // Sub-30% HP win -> +1.0 blood_purity in both extras and compiled fighter life map.
        settle_executed_duel(
            &mut db,
            &gd,
            CompileGraphs::default(),
            1,
            &spec,
            &mk_duel(true, 25.0, 100.0),
        );
        assert_eq!(
            db.people
                .get(ppid)
                .and_then(|p| p.extras.get("blood_purity")),
            Some(&json!(1.0))
        );
        assert_eq!(compiled_bp(&db), json!(1.0));
        // Comfortable >30% HP win -> unchanged at 1.0.
        settle_executed_duel(
            &mut db,
            &gd,
            CompileGraphs::default(),
            2,
            &spec,
            &mk_duel(true, 85.0, 100.0),
        );
        assert_eq!(compiled_bp(&db), json!(1.0));
        // Sub-30% HP loss -> unchanged at 1.0.
        settle_executed_duel(
            &mut db,
            &gd,
            CompileGraphs::default(),
            3,
            &spec,
            &mk_duel(false, 10.0, 100.0),
        );
        assert_eq!(compiled_bp(&db), json!(1.0));
    }
}
