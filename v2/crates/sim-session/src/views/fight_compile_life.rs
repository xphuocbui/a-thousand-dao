//! Authoritative `own.life.*` fact resolution for fighter compilation and Character Sheet
//! (`T-006` / `#02` / `RC-W2B-01`, `RC-W2B-02`, `RC-W2B-06`, `RC-W2B-12`).

use serde_json::{Value, json};
use sim_data::PersonRecord;
use sim_rules::character::stat_sheet::StatSheet;
use sim_state::WorldDb;

/// Bundled world/effect context passed into `build_counts_tags_life_meters` (`<= 7` args).
pub(crate) struct LifeEffectsCtx<'a> {
    pub db: &'a WorldDb,
    pub tech_effects: &'a [Value],
    pub held_effects: &'a [String],
}

/// Returns the max finite non-negative numeric value across `extras`, `fight_meters`, and
/// `interaction_flags` for `keys`, ignoring `null`/`bool`/non-finite values (`RC-W2B-06`).
pub(super) fn life_num_max(person: &PersonRecord, keys: &[&str]) -> f64 {
    let fm = person.fight_meters.as_ref().and_then(Value::as_object);
    let fl = person.interaction_flags.as_ref().and_then(Value::as_object);
    keys.iter()
        .flat_map(|&k| {
            [
                person.extras.get(k),
                fm.and_then(|m| m.get(k)),
                fl.and_then(|m| m.get(k)),
            ]
        })
        .filter_map(|v| v.and_then(Value::as_f64))
        .filter(|v| v.is_finite() && *v >= 0.0)
        .fold(0.0_f64, f64::max)
}

/// Authoritative renown shared by combat compilation and Character Sheet (`RC-W2B-06`).
pub(crate) fn resolve_person_renown(person: &PersonRecord, sheet: &StatSheet) -> f64 {
    life_num_max(
        person,
        &["renown", "danh_vong", "reputation", "tournament_renown"],
    )
    .max(sheet.total("renown").max(0.0))
}

/// Counts lethal `duel_win` and `mercy_execute` memories for legacy/fallback kill totals
/// (`RC-W2B-02`).
pub(super) fn person_memory_kill_count(person: &PersonRecord) -> f64 {
    person
        .memories
        .iter()
        .filter(|m| {
            let kind = m.get("kind").and_then(Value::as_str);
            kind == Some("mercy_execute")
                || (kind == Some("duel_win")
                    && m.get("lethal").and_then(Value::as_bool) == Some(true))
        })
        .count() as f64
}

/// Populates the 9 Way `own.life.*` facts read by `combat_effects.json` (`T-006` / `#02`)
/// from authoritative live [`PersonRecord`], [`WorldDb`], and [`StatSheet`] fields.
pub(super) fn insert_life_stat_facts(
    person: &PersonRecord,
    db: &WorldDb,
    sheet: &StatSheet,
    held_effects: &[String],
    life: &mut serde_json::Map<String, Value>,
) {
    let holds = |name: &str| held_effects.iter().any(|ef| ef == name);
    let kills = life_num_max(person, &["kill_count"]).max(person_memory_kill_count(person));
    let win_streak = [
        person.extras.get("win_streak"),
        person
            .fight_meters
            .as_ref()
            .and_then(|m| m.get("win_streak")),
        person
            .interaction_flags
            .as_ref()
            .and_then(|f| f.get("win_streak")),
    ]
    .into_iter()
    .find_map(|v| {
        v.and_then(Value::as_f64)
            .filter(|n| n.is_finite() && *n >= 0.0)
    })
    .unwrap_or(0.0);
    let trib_len = person
        .tribulation_buffs
        .as_ref()
        .and_then(Value::as_array)
        .map_or(0.0, |a| a.len() as f64);
    let tribs = life_num_max(person, &["tribulations_survived"]).max(trib_len);
    let sect_standing = person
        .parsed_sect_id()
        .zip(person.parsed_id())
        .and_then(|(s, pid)| {
            db.standing
                .get(&sim_world::sects::members::standing_key(s, pid))
                .or_else(|| db.standing.get(&format!("{pid}:{s}")))
                .or_else(|| db.standing.get(&format!("{s}:{pid}")))
                .map(|st| st.standing.max(0.0))
        })
        .unwrap_or(0.0);
    let mut merit = life_num_max(person, &["merit"])
        .max(sect_standing)
        .max(sheet.total("merit").max(0.0));
    if holds("Merit Outweighs Heaven") {
        merit = merit.max(life_num_max(person, &["merit_lifetime"]));
    }
    let renown = resolve_person_renown(person, sheet);
    let prep = person.extras.get("fight_prep");
    let tipsy_prep = prep
        .and_then(|fp| fp.get("tipsiness"))
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v >= 0.0)
        .unwrap_or(0.0);
    let mut tipsiness = tipsy_prep.max(life_num_max(person, &["tipsiness", "tuu_tipsy"]));
    if tipsiness <= 0.0 {
        tipsiness = if holds("Drink Deep") {
            30.0
        } else if holds("Spirit Wine") {
            15.0
        } else {
            0.0
        };
    }
    if holds("A Thousand Cups Never Drunk") {
        tipsiness = tipsiness.min(20.0);
    }
    let soul_cap = if holds("Ninefold Lantern") { 18.0 } else { 9.0 };
    let prep_lantern = prep
        .and_then(|fp| fp.get("hoang_tuyen_lantern"))
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v >= 0.0)
        .unwrap_or(0.0);
    let soul_charges = life_num_max(person, &["soul_charges"])
        .max(kills.min(soul_cap))
        .max(prep_lantern);
    for (k, v) in [
        ("kill_count", kills),
        ("win_streak", win_streak),
        ("tribulations_survived", tribs),
        ("merit", merit),
        ("renown", renown),
        ("tipsiness", tipsiness),
        ("calamity_marks", life_num_max(person, &["calamity_marks"])),
        ("blood_purity", life_num_max(person, &["blood_purity"])),
        ("soul_charges", soul_charges),
    ] {
        life.insert(k.to_owned(), json!(v.max(0.0)));
    }
}
