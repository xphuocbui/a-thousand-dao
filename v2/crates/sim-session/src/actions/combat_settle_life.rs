//! Post-duel live updates for `own.life.*` stats (`T-006` / `RC-W2B-01`).

use serde_json::{Value, json};
use sim_combat::tribulation::PrepTalismanUse;
use sim_core::{ItemId, PersonId};
use sim_data::records_entities::PersonDiagramRecord;
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::stat_sheet::StatSheet;
use sim_state::WorldDb;

use super::combat_settle::{ExecutedDuel, PlayerDuelSpec, apply_combat_life_cost, is_free_stock};
use crate::actions::{item_template_id, parse_item_id};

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

/// Maximum permanent battle scars tracked on `person.extras["scars"]` (`T-029`).
const MAX_PERSON_SCARS: usize = 24;

/// Appends a permanent scar/ordeal entry onto `person.extras["scars"]` (`T-029`).
pub(crate) fn append_person_scar(
    person: &mut sim_data::PersonRecord,
    id: &str,
    label: &str,
    year: i32,
    source_name: Option<&str>,
    severity: &str,
) {
    append_person_scar_with_fid(person, id, label, year, source_name, severity, None);
}

fn append_person_scar_with_fid(
    person: &mut sim_data::PersonRecord,
    id: &str,
    label: &str,
    year: i32,
    source_name: Option<&str>,
    severity: &str,
    fight_id: Option<&str>,
) {
    let mut scars = person
        .extras
        .get("scars")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let mut entry = json!({
        "id": id,
        "label": label,
        "year": year,
        "source_name": source_name,
        "severity": severity,
    });
    if let Some(fid) = fight_id.filter(|s| !s.trim().is_empty())
        && let Some(obj) = entry.as_object_mut()
    {
        obj.insert("fight_id".to_owned(), Value::String(fid.to_owned()));
    }
    scars.push(entry);
    if scars.len() > MAX_PERSON_SCARS {
        let excess = scars.len() - MAX_PERSON_SCARS;
        scars.drain(0..excess);
    }
    person
        .extras
        .insert("scars".to_owned(), Value::Array(scars));
}

/// Removes a trailing `"duel_defeat_wound"` scar stamped by a fatal event duel (`RC-W6AR4-02`)
/// before `end_player_life` snapshots `person` for `ol_scarred_survivor` evaluation.
pub(crate) fn pop_fatal_event_duel_scar(
    db: &mut WorldDb,
    pid: PersonId,
    killer_id: Option<PersonId>,
    abs_season: i64,
) {
    let Some(p) = db.people.get_mut(pid) else {
        return;
    };
    let Some(scars) = p.extras.get_mut("scars").and_then(Value::as_array_mut) else {
        return;
    };
    let matches_fatal = scars.last().is_some_and(|last| {
        let is_wound = last.get("id").and_then(Value::as_str) == Some("duel_defeat_wound");
        let fid = last.get("fight_id").and_then(Value::as_str).unwrap_or("");
        if !is_wound || fid.is_empty() {
            return false;
        }
        if let Some(kid) = killer_id {
            fid == format!("event_combat_{pid}_{kid}_{abs_season}")
        } else {
            fid.starts_with(&format!("event_combat_{pid}_"))
                && fid.ends_with(&format!("_{abs_season}"))
        }
    });
    if matches_fatal {
        scars.pop();
        if scars.is_empty() {
            p.extras.shift_remove("scars");
        }
    }
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum DuelLifeOutcome {
    Win,
    Loss,
    Draw,
}

fn classify_duel_life_outcome(duel: &ExecutedDuel) -> DuelLifeOutcome {
    match duel.result.win_code() {
        "A" => DuelLifeOutcome::Win,
        "B" => DuelLifeOutcome::Loss,
        "flight" => match duel.result.fled_side_str() {
            "b" => DuelLifeOutcome::Win,
            "a" => DuelLifeOutcome::Loss,
            _ => DuelLifeOutcome::Draw,
        },
        _ => DuelLifeOutcome::Draw,
    }
}

fn current_world_year(db: &WorldDb) -> i32 {
    db.world
        .w_clock
        .as_ref()
        .and_then(|c| c.get("year"))
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32
}

/// Settles `win_streak`, `best_win_streak`, `duel_wins`, `duel_losses`, permanent battle scars,
/// `merit` (righteous victory), `blood_purity` (`< 30%` HP victory), and `calamity_marks`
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
    let outcome = classify_duel_life_outcome(duel);
    if outcome == DuelLifeOutcome::Draw {
        return;
    }
    let held = p_sheet.held_effects();
    let holds = |name: &str| held.iter().any(|ef| ef == name);
    let has_hundred = holds("Hundred Battles Unbeaten");
    let has_court = holds("Court Disaster");
    let has_ten_k = holds("Ten Thousand Trials");
    let has_every_calamity = holds("Every Calamity Makes You Stronger");

    let (opp_realm, opp_wicked, opp_name) =
        db.people
            .get(spec.opponent_pid)
            .map_or((0_i64, false, None), |o| {
                let kills = get_f64_nonneg(o, "kill_count");
                let name = (!o.name.trim().is_empty()).then(|| o.name.clone());
                (o.realm_index, is_demonic_person(o) || kills >= 1.0, name)
            });
    let cur_year = current_world_year(db);

    let mut loss_lifespan_years = 0.0_f64;
    if let Some(p) = db.people.get_mut(spec.player_pid) {
        let cur_streak = get_f64_nonneg(p, "win_streak");
        let best_streak = get_f64_nonneg(p, "best_win_streak").max(cur_streak);
        let cur_wins = get_f64_nonneg(p, "duel_wins");
        let cur_losses = get_f64_nonneg(p, "duel_losses");
        let cur_marks = get_f64_nonneg(p, "calamity_marks");
        let mark_cap = if has_ten_k { 60.0 } else { 30.0 };

        if outcome == DuelLifeOutcome::Win {
            let next_streak = cur_streak + 1.0;
            p.extras.insert("win_streak".to_owned(), json!(next_streak));
            p.extras.insert(
                "best_win_streak".to_owned(),
                json!(best_streak.max(next_streak)),
            );
            p.extras
                .insert("duel_wins".to_owned(), json!(cur_wins + 1.0));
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
                append_person_scar(
                    p,
                    "duel_narrow_escape",
                    "Bloodied Victor's Scar",
                    cur_year,
                    opp_name.as_deref(),
                    "grave",
                );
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
            p.extras
                .insert("duel_losses".to_owned(), json!(cur_losses + 1.0));
            append_person_scar_with_fid(
                p,
                "duel_defeat_wound",
                "Duel Wound Scar",
                cur_year,
                opp_name.as_deref(),
                "minor",
                Some(&duel.fight_id),
            );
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

/// Increments `calamity_marks` and records a Heavenly Tribulation scar (`T-006`, `T-029`).
pub fn grant_tribulation_calamity_marks(db: &mut WorldDb, pid: PersonId, held_effects: &[String]) {
    let holds = |name: &str| held_effects.iter().any(|ef| ef == name);
    let gain = if holds("Mark of Survival") { 2.0 } else { 1.0 };
    let cap = if holds("Ten Thousand Trials") {
        60.0
    } else {
        30.0
    };
    let cur_year = current_world_year(db);
    if let Some(p) = db.people.get_mut(pid) {
        let cur = get_f64_nonneg(p, "calamity_marks");
        p.extras
            .insert("calamity_marks".to_owned(), json!((cur + gain).min(cap)));
        append_person_scar(
            p,
            "tribulation_mark",
            "Heavenly Tribulation Brand",
            cur_year,
            None,
            "mortal",
        );
    }
}

pub(crate) fn prep_token_str(v: &Value) -> Option<&str> {
    v.as_str()
        .or_else(|| v.get("item_id").and_then(Value::as_str))
        .or_else(|| v.get("template").and_then(Value::as_str))
        .or_else(|| v.get("template_id").and_then(Value::as_str))
        .map(str::trim)
        .filter(|s| !s.is_empty())
}

/// Resolves an armed offense/defense fight-prep talisman matching `fight_compile_talismans` (`RC17-5A-03`).
pub(crate) fn resolve_duel_prep(
    p: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    eff_sit: &str,
    is_off: bool,
    has_ward: bool,
) -> Option<(PrepTalismanUse, ItemId)> {
    let (leg_k, want_use) = if is_off {
        ("offense_prep", "prep_offense")
    } else {
        ("defense_prep", "prep_defense")
    };
    let has_c = |d: &&PersonDiagramRecord| {
        d.offense_talisman
            .as_deref()
            .is_some_and(|s| !s.trim().is_empty())
            || d.defense_talisman
                .as_deref()
                .is_some_and(|s| !s.trim().is_empty())
            || d.diagram_id.as_deref().is_some_and(|s| !s.is_empty())
            || !d.id.is_empty()
    };
    let preset = if eff_sit.eq_ignore_ascii_case("ambush") {
        p.diagram_preset_ambush.as_ref()
    } else {
        p.diagram_preset_foreseen.as_ref()
    }
    .filter(has_c)
    .or(p.diagram.as_ref());
    let slot_raw = preset
        .and_then(|d| {
            if is_off {
                d.offense_talisman.as_deref()
            } else {
                d.defense_talisman.as_deref()
            }
        })
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let tok = p
        .extras
        .get("fight_prep")
        .and_then(|fp| fp.get(leg_k))
        .and_then(prep_token_str)
        .or(slot_raw)
        .or_else(|| p.extras.get(leg_k).and_then(prep_token_str))?;
    let p_str = p.id.as_str();
    let check = |iid: ItemId, it: &ItemRecord| -> Option<(PrepTalismanUse, ItemId)> {
        if !is_free_stock(it, p_str)
            || it.kind.as_deref() != Some("talisman")
            || it.is_phu_bao == Some(true)
        {
            return None;
        }
        let tpl = item_template_id(it);
        let tdef = gd.crafting_talismans.talismans.get_by_key(tpl)?;
        let cat = tdef
            .fields
            .get("category")
            .and_then(DataVal::as_str)
            .unwrap_or(tdef.category.as_str());
        let use_k = tdef
            .fields
            .get("use")
            .and_then(DataVal::as_str)
            .unwrap_or(tdef.use_kind.as_str());
        let tier = it.tier.or(it.grade).unwrap_or(0);
        let gate = tdef
            .fields
            .get("fight_payload")
            .and_then(|fp| fp.get("scope_gate"))
            .and_then(DataVal::as_str)
            .unwrap_or("");
        if cat != "fight_prep"
            || use_k != want_use
            || tier > p.realm_index
            || ((tpl == "huyen_thuan_phu" || gate == "has_slotted_shield_ward") && !has_ward)
        {
            return None;
        }
        Some((
            PrepTalismanUse {
                template: tpl.to_owned(),
                tier: tier as i32,
            },
            iid,
        ))
    };
    if let Some(iid) = parse_item_id(tok)
        && let Some(it) = db.items.get(iid)
    {
        return check(iid, it);
    }
    let mut best: Option<(i64, String, PrepTalismanUse, ItemId)> = None;
    for &iid in db.items_by_owner(p_str) {
        if let Some(it) = db.items.get(iid)
            && (it.id == tok || item_template_id(it) == tok)
            && let Some((u, id)) = check(iid, it)
        {
            let t = i64::from(u.tier);
            if best
                .as_ref()
                .is_none_or(|(bt, bid, _, _)| t > *bt || (t == *bt && it.id < *bid))
            {
                best = Some((t, it.id.clone(), u, id));
            }
        }
    }
    best.map(|(_, _, u, id)| (u, id))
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
            fight_id: "test_duel_1".to_owned(),
            playback: None,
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

    #[test]
    fn t029_duel_flight_and_draw_outcome_classification() {
        let ppid = PersonId::from_u32(1).expect("pid");
        let opid = PersonId::from_u32(2).expect("oid");
        let mut db = WorldDb::default();
        let mut p_rec = PersonRecord {
            id: ppid.to_string(),
            alive: true,
            is_player: true,
            age: 30.0,
            realm_index: 2,
            ..PersonRecord::default()
        };
        p_rec.extras.insert("win_streak".to_owned(), json!(12.0));
        p_rec
            .extras
            .insert("best_win_streak".to_owned(), json!(12.0));
        p_rec.extras.insert("duel_wins".to_owned(), json!(12.0));
        p_rec.extras.insert("duel_losses".to_owned(), json!(0.0));
        p_rec
            .extras
            .insert("calamity_marks".to_owned(), json!(10.0));
        db.upsert_person(ppid, p_rec);
        db.upsert_person(
            opid,
            PersonRecord {
                id: opid.to_string(),
                alive: true,
                name: "Rival".to_owned(),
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
        let held = vec![
            "Hundred Battles Unbeaten".to_owned(),
            "Every Calamity Makes You Stronger".to_owned(),
        ];
        let p_init = db.people.get(ppid).expect("player").clone();
        let sheet = sim_rules::character::stat_sheet::build_numeric(
            &p_init,
            &gd,
            &sim_rules::character::stat_sheet::SheetContext {
                held_effects: &held,
                ..sim_rules::character::stat_sheet::SheetContext::default()
            },
        );

        // 1. Opponent flight (`ending = 2, fled_side = 2` -> "flight"+"b") counts as Win.
        let mut opp_fled = mk_duel(false, 80.0, 100.0);
        opp_fled.result.winner = -1;
        opp_fled.result.ending = 2;
        opp_fled.result.fled_side = 2;
        settle_duel_life_stats(&mut db, &sheet, &spec, &opp_fled);
        let p = db.people.get(ppid).expect("player");
        assert_eq!(p.extras.get("win_streak"), Some(&json!(13.0)));
        assert_eq!(p.extras.get("best_win_streak"), Some(&json!(13.0)));
        assert_eq!(p.extras.get("duel_wins"), Some(&json!(13.0)));
        assert_eq!(p.extras.get("duel_losses"), Some(&json!(0.0)));
        assert_eq!(p.extras.get("calamity_marks"), Some(&json!(10.0)));
        assert!((p.age - 30.0).abs() < 1e-9);
        assert!(p.extras.get("scars").is_none());

        // 2. Timeout (`timed_out = true`), Draw (`ending = 0, winner = -1`), and mutual flight
        //    (`ending = 2, fled_side = 3` -> "flight"+"both") are neutral no-ops.
        for (ending, winner, fled_side, timed_out) in
            [(1, -1, 0, true), (0, -1, 0, false), (2, -1, 3, false)]
        {
            let mut draw = mk_duel(false, 80.0, 100.0);
            draw.result.ending = ending;
            draw.result.winner = winner;
            draw.result.fled_side = fled_side;
            draw.result.timed_out = timed_out;
            settle_duel_life_stats(&mut db, &sheet, &spec, &draw);
            let p = db.people.get(ppid).expect("player");
            assert_eq!(p.extras.get("win_streak"), Some(&json!(13.0)));
            assert_eq!(p.extras.get("duel_losses"), Some(&json!(0.0)));
            assert_eq!(p.extras.get("calamity_marks"), Some(&json!(10.0)));
            assert!((p.age - 30.0).abs() < 1e-9);
            assert!(p.extras.get("scars").is_none());
        }

        // 3. Player flight (`ending = 2, fled_side = 1` -> "flight"+"a") counts as Loss.
        let mut player_fled = mk_duel(false, 40.0, 100.0);
        player_fled.result.winner = -1;
        player_fled.result.ending = 2;
        player_fled.result.fled_side = 1;
        player_fled.fight_id = "event_combat_p1_p2_4800".to_owned();
        settle_duel_life_stats(&mut db, &sheet, &spec, &player_fled);
        let p = db.people.get(ppid).expect("player");
        assert_eq!(p.extras.get("win_streak"), Some(&json!(0.0)));
        assert_eq!(p.extras.get("duel_losses"), Some(&json!(1.0)));
        assert_eq!(p.extras.get("calamity_marks"), Some(&json!(4.0)));
        assert!(p.extras.get("scars").is_some());
    }
}
