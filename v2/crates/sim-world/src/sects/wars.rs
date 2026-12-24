//! Sect wars, conquest, diplomacy actions, and fall handling.
//!
//! CRITICAL (Mutation Bug #6, commit `64b8fa496`):
//! On conquest fall (`check_fall`), surviving loyalist NPCs MUST remain attached to the
//! fallen sect (`sect_id` untouched!) so they drift naturally over subsequent seasons in
//! `politics::tick_fallen_loyalist_drift`.

use serde_json::{Map, Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId, SectId, SimResult, gmath};
use sim_data::EventRecord;
use sim_state::{Holder, MoneyCause, WorldDb};

/// Active war record stored inside `db.world.w_wars["wars"]`.
#[derive(Debug, Clone, PartialEq)]
pub struct WarRecord {
    pub attacker: SectId,
    pub defender: SectId,
    pub goal: String,
    pub target_region: Option<String>,
    pub warscore: i64,
    pub goal_threshold: i64,
    pub started_year: i32,
    pub started_season: u32,
}

/// Player/sect diplomacy action kind.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum DiplomacyAction {
    ProposeTruce,
    RallyWarBanner,
    SendPactEnvoy,
}

/// Scales pair war odds by Storyteller `war_mult`.
#[must_use]
pub fn effective_war_odds(pair_odds: f64, war_mult: f64) -> f64 {
    if (war_mult - 1.0).abs() <= 1e-9 {
        pair_odds
    } else {
        (pair_odds * war_mult.max(0.0)).clamp(0.0, 1.0)
    }
}

/// Defense multiplier for a defending sect (great seat and military investment bonus).
#[must_use]
pub fn war_defense_mult(db: &WorldDb, defender: SectId) -> f64 {
    let Some(s) = db.sects.get(defender) else {
        return 1.0;
    };
    let is_great = if s.kind.as_deref() == Some("great") {
        0.15
    } else {
        0.0
    };
    let mil_lv = s
        .levels
        .as_ref()
        .and_then(Value::as_object)
        .and_then(|m| m.get("military"))
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    (1.0 + is_great + (mil_lv * 0.03).min(0.45)).max(1.0)
}

/// Opens a war between `attacker` and `defender` inside `db.world.w_wars`.
pub fn open_war(db: &mut WorldDb, war: &WarRecord) {
    let wars_map = db.world.w_wars.get_or_insert_with(Default::default);
    let mut list = match wars_map.get(&"wars".to_owned()) {
        Some(Value::Array(arr)) => arr.clone(),
        _ => Vec::new(),
    };
    list.push(json!({
        "a": war.attacker.to_string(),
        "d": war.defender.to_string(),
        "goal": war.goal,
        "target_region": war.target_region,
        "warscore": war.warscore,
        "goal_threshold": war.goal_threshold,
        "started_year": war.started_year,
        "started_season": war.started_season,
    }));
    wars_map.insert("wars".to_owned(), Value::Array(list));
    open_war_log(db, war, year_hint(war), war.started_season);
    set_relation_pair(db, war.attacker, war.defender, "war");
}

/// Executes a diplomacy action (`truce`, `rally`, `envoy`) on `(actor, target)`.
pub fn diplomacy_action(
    db: &mut WorldDb,
    actor: SectId,
    target: SectId,
    action: DiplomacyAction,
) -> bool {
    match action {
        DiplomacyAction::ProposeTruce => {
            remove_active_war(db, actor, target);
            set_relation_pair(db, actor, target, "truce");
            true
        }
        DiplomacyAction::RallyWarBanner => shift_warscore(db, actor, target, 10),
        DiplomacyAction::SendPactEnvoy => {
            shift_attitude(db, actor, target, 12.0);
            shift_attitude(db, target, actor, 12.0);
            true
        }
    }
}

/// Advances all active wars, concluding decisive wars and triggering [`check_fall`].
pub fn resolve_wars(
    db: &mut WorldDb,
    strength: &OrdMap<SectId, f64>,
    year: i32,
    season: u32,
    rng: &mut GodotPcg32,
) -> SimResult<usize> {
    let wars_raw: Vec<Value> = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get(&"wars".to_owned()))
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    if wars_raw.is_empty() {
        return Ok(0);
    }
    let mut survivors = Vec::new();
    let mut concluded = 0usize;
    for raw in wars_raw {
        let Some(obj) = raw.as_object() else {
            continue;
        };
        let (Some(a), Some(d)) = (
            obj.get("a")
                .and_then(Value::as_str)
                .and_then(|s| s.parse::<SectId>().ok()),
            obj.get("d")
                .and_then(Value::as_str)
                .and_then(|s| s.parse::<SectId>().ok()),
        ) else {
            continue;
        };
        let sa = strength.get(&a).copied().unwrap_or(1.0);
        let sd = strength.get(&d).copied().unwrap_or(1.0) * war_defense_mult(db, d);
        let p_a = (sa / (sa + sd).max(1e-6)).clamp(0.1, 0.9);
        let delta = if f64::from(rng.randf()) < p_a {
            15
        } else {
            -15
        };
        let score = obj.get("warscore").and_then(Value::as_i64).unwrap_or(0) + delta;
        let thresh = obj
            .get("goal_threshold")
            .and_then(Value::as_i64)
            .unwrap_or(60)
            .max(1);
        if score >= thresh {
            conclude_war(db, a, d, year, season)?;
            concluded += 1;
        } else if score <= -thresh {
            conclude_war(db, d, a, year, season)?;
            concluded += 1;
        } else {
            let mut next = obj.clone();
            next.insert("warscore".to_owned(), Value::from(score));
            survivors.push(Value::Object(next));
        }
    }
    if let Some(wm) = db.world.w_wars.as_mut() {
        wm.insert("wars".to_owned(), Value::Array(survivors));
    }
    Ok(concluded)
}

/// Concludes a war with `victor` defeating `loser`, transferring a region (if held) and calling [`check_fall`].
pub fn conclude_war(
    db: &mut WorldDb,
    victor: SectId,
    loser: SectId,
    year: i32,
    season: u32,
) -> SimResult<bool> {
    let loser_s = loser.to_string();
    let victor_s = victor.to_string();
    let transfer_rid = db
        .regions
        .iter()
        .find(|(_, r)| r.holder.as_ref().and_then(Value::as_str) == Some(loser_s.as_str()))
        .map(|(rid, _)| rid);
    if let Some(rid) = transfer_rid
        && let Some(reg) = db.regions.get_mut(rid)
    {
        reg.holder = Some(Value::String(victor_s.clone()));
        if let Some(ls) = db.sects.get_mut(loser) {
            let rid_s = rid.to_string();
            ls.regions.retain(|r| r != &rid_s);
        }
        if let Some(vs) = db.sects.get_mut(victor) {
            let rid_s = rid.to_string();
            if !vs.regions.contains(&rid_s) {
                vs.regions.push(rid_s);
            }
        }
    }
    set_relation_pair(db, victor, loser, "truce");
    log_war_ended(db, victor, loser, year, season);
    check_fall(db, loser, victor, year, season)
}

/// Checks if `defender` holds zero remaining regions; if so, marks it `"fallen"`, transfers
/// places/vassals/treasury to `victor`, and **PRESERVES surviving loyalist NPCs** on the fallen
/// sect (`sect_id` unchanged!) so they drift naturally in subsequent seasons (Mutation Bug #6, `64b8fa496`).
pub fn check_fall(
    db: &mut WorldDb,
    defender: SectId,
    victor: SectId,
    year: i32,
    season: u32,
) -> SimResult<bool> {
    let def_s = defender.to_string();
    let has_region = db
        .regions
        .iter()
        .any(|(_, r)| r.holder.as_ref().and_then(Value::as_str) == Some(def_s.as_str()));
    if has_region {
        return Ok(false);
    }
    let vic_s = victor.to_string();
    for (_, pl) in db.places.iter_mut() {
        if pl.holder.as_ref().and_then(Value::as_str) == Some(def_s.as_str()) {
            pl.holder = Some(Value::String(vic_s.clone()));
        }
        if pl.territory.as_ref().and_then(Value::as_str) == Some(def_s.as_str()) {
            pl.territory = Some(Value::String(vic_s.clone()));
        }
    }
    // Reassign active vassals to victor.
    let vassals: Vec<SectId> = db
        .sects
        .iter()
        .filter(|(_, s)| {
            s.lord_id.as_deref() == Some(def_s.as_str()) && s.status.as_deref() == Some("active")
        })
        .map(|(sid, _)| sid)
        .collect();
    for vid in vassals {
        if let Some(vs) = db.sects.get_mut(vid) {
            vs.lord_id = Some(vic_s.clone());
        }
    }

    // CRITICAL (Mutation Bug #6, commit 64b8fa496):
    // Keep surviving loyalist NPCs attached (`sect_id` stays `defender`). Do NOT detach them here!
    let abs_season = i64::from(year) * 4 + i64::from(season);
    let mut def_name = def_s.clone();
    if let Some(d) = db.sects.get_mut(defender) {
        def_name = d.name.clone();
        d.status = Some("fallen".to_owned());
        d.state = Some("fallen".to_owned());
        d.fell_year = Some(i64::from(year));
        d.extras
            .insert("fell_season".to_owned(), Value::from(i64::from(season)));
        d.extras
            .insert("fell_abs_season".to_owned(), Value::from(abs_season));
        d.extras
            .insert("conquered_by".to_owned(), Value::String(vic_s.clone()));
    }
    sanitize_fallen_roster(db, defender);

    // Transfer 50% of remaining treasury to victor, burn remainder via `MoneyLedger`.
    let bal = db.ledger.balance(&Holder::Sect(defender)).max(0.0);
    if bal > 0.0 {
        let half = 0.5 * bal;
        let moved = db.ledger.transfer(
            &Holder::Sect(defender),
            &Holder::Sect(victor),
            half,
            &MoneyCause::Moved("sect_shatter".to_owned()),
        )?;
        let rem = (bal - moved).max(0.0);
        if rem > 0.0 {
            let _ = db.ledger.burn(
                &Holder::Sect(defender),
                rem,
                &MoneyCause::Custom("sect_shatter".to_owned()),
            )?;
        }
    }

    if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("sect_fallen".to_owned()),
                text: format!("{def_name} diệt vong."),
                news: Some(true),
                people: vec![json!(def_s), json!(vic_s)],
                data: Some(json!({
                    "category": "sects",
                    "sect_id": def_s,
                    "conquered_by": vic_s,
                })),
                ..EventRecord::default()
            },
        );
    }
    Ok(true)
}

/// Removes dead or reassigned entries from a fallen sect's `members` and `leader_id`.
pub fn sanitize_fallen_roster(db: &mut WorldDb, sect_id: SectId) {
    let sid_s = sect_id.to_string();
    let Some((raw_members, raw_leader)) = db
        .sects
        .get(sect_id)
        .map(|s| (s.members.clone(), s.leader_id.clone()))
    else {
        return;
    };
    let mut clean = Vec::new();
    for m in raw_members {
        if clean.contains(&m) {
            continue;
        }
        if let Ok(pid) = m.parse::<PersonId>()
            && db
                .people
                .get(pid)
                .is_some_and(|p| p.alive && p.sect_id.as_deref() == Some(sid_s.as_str()))
        {
            clean.push(m);
        }
    }
    let valid_leader = raw_leader.filter(|lid| {
        lid.parse::<PersonId>().ok().is_some_and(|pid| {
            db.people
                .get(pid)
                .is_some_and(|p| p.alive && p.sect_id.as_deref() == Some(sid_s.as_str()))
        })
    });
    if let Some(s) = db.sects.get_mut(sect_id) {
        s.members = clean;
        s.leader_id = valid_leader;
    }
}

fn year_hint(war: &WarRecord) -> i32 {
    war.started_year
}

fn open_war_log(db: &mut WorldDb, war: &WarRecord, year: i32, season: u32) {
    let a_name = db
        .sects
        .get(war.attacker)
        .map_or_else(|| war.attacker.to_string(), |s| s.name.clone());
    let d_name = db
        .sects
        .get(war.defender)
        .map_or_else(|| war.defender.to_string(), |s| s.name.clone());
    let goal = &war.goal;
    let pick =
        (sim_core::fnv1a_32_str(&format!("wdecl:{year}:{season}:{a_name}:{d_name}")) as usize) % 4;
    let text = match pick {
        0 => format!("War drums sounded as {a_name} moved against {d_name} ({goal})."),
        1 => format!("Banners crossed the border: {a_name} declared war on {d_name}."),
        2 => format!("Frontier envoys withdrew after {a_name} challenged {d_name} to open war."),
        _ => format!("Old grievances flared when {a_name} opened hostilities with {d_name}."),
    };
    if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("war_declared".to_owned()),
                kind: Some("war_declared".to_owned()),
                text,
                news: Some(true),
                people: vec![
                    json!(war.attacker.to_string()),
                    json!(war.defender.to_string()),
                ],
                data: Some(json!({
                    "category": "war_declared",
                    "attacker": war.attacker.to_string(),
                    "defender": war.defender.to_string(),
                    "goal": goal,
                    "newsworthy": true,
                })),
                ..EventRecord::default()
            },
        );
    }
}

fn log_war_ended(db: &mut WorldDb, victor: SectId, loser: SectId, year: i32, season: u32) {
    let v_name = db
        .sects
        .get(victor)
        .map_or_else(|| victor.to_string(), |s| s.name.clone());
    let l_name = db
        .sects
        .get(loser)
        .map_or_else(|| loser.to_string(), |s| s.name.clone());
    let pick =
        (sim_core::fnv1a_32_str(&format!("wend:{year}:{season}:{v_name}:{l_name}")) as usize) % 4;
    let text = match pick {
        0 => format!("{v_name} sealed peace in {year}; {l_name} ended the war."),
        1 => format!("{l_name} conceded peace terms to {v_name} as bells rang ({year})."),
        2 => format!("{v_name} and {l_name} closed hostilities under a truce ({year})."),
        _ => format!("{year} closed with {v_name} forcing peace upon {l_name}."),
    };
    if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("war_ended".to_owned()),
                kind: Some("war_ended".to_owned()),
                text,
                news: Some(true),
                people: vec![json!(victor.to_string()), json!(loser.to_string())],
                data: Some(json!({
                    "category": "war_ended",
                    "victor": victor.to_string(),
                    "loser": loser.to_string(),
                    "newsworthy": true,
                })),
                ..EventRecord::default()
            },
        );
    }
}

fn set_relation_pair(db: &mut WorldDb, a: SectId, b: SectId, rel: &str) {
    let bs = b.to_string();
    let as_ = a.to_string();
    if let Some(sa) = db.sects.get_mut(a) {
        let mut m = match sa.relation.take() {
            Some(Value::Object(m)) => m,
            _ => Map::new(),
        };
        m.insert(bs, Value::String(rel.to_owned()));
        sa.relation = Some(Value::Object(m));
    }
    if let Some(sb) = db.sects.get_mut(b) {
        let mut m = match sb.relation.take() {
            Some(Value::Object(m)) => m,
            _ => Map::new(),
        };
        m.insert(as_, Value::String(rel.to_owned()));
        sb.relation = Some(Value::Object(m));
    }
}

fn remove_active_war(db: &mut WorldDb, a: SectId, b: SectId) {
    let (as_, bs) = (a.to_string(), b.to_string());
    let Some(wm) = db.world.w_wars.as_mut() else {
        return;
    };
    if let Some(Value::Array(arr)) = wm.get_mut(&"wars".to_owned()) {
        arr.retain(|v| {
            let wa = v.get("a").and_then(Value::as_str).unwrap_or("");
            let wd = v.get("d").and_then(Value::as_str).unwrap_or("");
            !((wa == as_ && wd == bs) || (wa == bs && wd == as_))
        });
    }
}

fn shift_warscore(db: &mut WorldDb, actor: SectId, target: SectId, delta: i64) -> bool {
    let (as_, ts) = (actor.to_string(), target.to_string());
    let Some(wm) = db.world.w_wars.as_mut() else {
        return false;
    };
    let Some(Value::Array(arr)) = wm.get_mut(&"wars".to_owned()) else {
        return false;
    };
    for v in arr.iter_mut() {
        let Some(obj) = v.as_object_mut() else {
            continue;
        };
        let wa = obj.get("a").and_then(Value::as_str).unwrap_or("");
        let wd = obj.get("d").and_then(Value::as_str).unwrap_or("");
        if wa == as_ && wd == ts {
            let cur = obj.get("warscore").and_then(Value::as_i64).unwrap_or(0);
            obj.insert("warscore".to_owned(), Value::from(cur + delta));
            return true;
        }
        if wa == ts && wd == as_ {
            let cur = obj.get("warscore").and_then(Value::as_i64).unwrap_or(0);
            obj.insert("warscore".to_owned(), Value::from(cur - delta));
            return true;
        }
    }
    false
}

fn shift_attitude(db: &mut WorldDb, a: SectId, b: SectId, delta: f64) {
    let bs = b.to_string();
    if let Some(sa) = db.sects.get_mut(a) {
        let mut att = match sa.attitude.take() {
            Some(Value::Object(m)) => m,
            _ => Map::new(),
        };
        let cur = att.get(&bs).and_then(Value::as_f64).unwrap_or(0.0);
        let next = (cur + delta).clamp(-100.0, 100.0);
        att.insert(bs, Value::from(gmath::round(next)));
        sa.attitude = Some(Value::Object(att));
    }
}
