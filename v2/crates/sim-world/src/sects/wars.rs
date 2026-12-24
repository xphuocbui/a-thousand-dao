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
/// Ignores duplicate active war pairs and records symmetric `last_war_year` timestamps
/// so scripted and AI war declarations share one cooldown ledger.
pub fn open_war(db: &mut WorldDb, war: &WarRecord) {
    let a_s = war.attacker.to_string();
    let d_s = war.defender.to_string();
    let already_active = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter().any(|v| {
                let wa = v.get("a").and_then(Value::as_str).unwrap_or("");
                let wd = v.get("d").and_then(Value::as_str).unwrap_or("");
                (wa == a_s && wd == d_s) || (wa == d_s && wd == a_s)
            })
        });
    if already_active {
        return;
    }
    if let Some(sa) = db.sects.get_mut(war.attacker) {
        sa.extras.insert(
            format!("last_war_year:{d_s}"),
            Value::from(i64::from(war.started_year)),
        );
    }
    if let Some(sb) = db.sects.get_mut(war.defender) {
        sb.extras.insert(
            format!("last_war_year:{a_s}"),
            Value::from(i64::from(war.started_year)),
        );
    }
    let wars_map = db.world.w_wars.get_or_insert_with(Default::default);
    let mut list = match wars_map.get("wars") {
        Some(Value::Array(arr)) => arr.clone(),
        _ => Vec::new(),
    };
    list.push(json!({
        "a": a_s,
        "d": d_s,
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
        .and_then(|m| m.get("wars"))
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

/// Concludes a war with `victor` defeating `loser`, honoring stored `goal` and `target_region`
/// (`"territory"`/`"region"`/`"site"`, `"vassal"`, `"compact_enforce"`) and calling [`check_fall`].
pub fn conclude_war(
    db: &mut WorldDb,
    victor: SectId,
    loser: SectId,
    year: i32,
    season: u32,
) -> SimResult<bool> {
    let loser_s = loser.to_string();
    let victor_s = victor.to_string();
    // Look up stored war goal & target_region before removing the war entry.
    let (goal, target_region_opt) = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
        .and_then(|arr| {
            arr.iter().find_map(|v| {
                let wa = v.get("a").and_then(Value::as_str).unwrap_or("");
                let wd = v.get("d").and_then(Value::as_str).unwrap_or("");
                let matches =
                    (wa == victor_s && wd == loser_s) || (wa == loser_s && wd == victor_s);
                if matches {
                    let g = v
                        .get("goal")
                        .and_then(Value::as_str)
                        .unwrap_or("region")
                        .to_owned();
                    let tr = v
                        .get("target_region")
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned);
                    Some((g, tr))
                } else {
                    None
                }
            })
        })
        .unwrap_or_else(|| ("region".to_owned(), None));

    match goal.as_str() {
        "compact_enforce" => {
            // Compact enforcement takes zero land; imposes fine (20% of treasury) + truce.
            let bal = db.ledger.balance(&Holder::Sect(loser)).max(0.0);
            let fine = bal * 0.2;
            if fine > 0.0 {
                let _ = db.ledger.transfer(
                    &Holder::Sect(loser),
                    &Holder::Sect(victor),
                    fine,
                    &MoneyCause::Moved("compact_fine".to_owned()),
                );
            }
        }
        "vassal" => {
            let loser_has_regions = db
                .regions
                .iter()
                .any(|(_, r)| r.holder.as_ref().and_then(Value::as_str) == Some(loser_s.as_str()));
            if loser_has_regions
                && let Some(ls) = db.sects.get_mut(loser)
                && ls.status.as_deref() == Some("active")
            {
                ls.lord_id = Some(victor_s.clone());
                ls.loyalty = Some(50.0);
                ls.loyalty_state = Some(Value::String("wavering".to_owned()));
            }
        }
        _ => {
            // Honor `target_region` when still held by `loser`, else fall back to first held region.
            let transfer_rid = target_region_opt
                .as_deref()
                .and_then(|tr| tr.parse::<sim_core::RegionId>().ok())
                .filter(|&rid| {
                    db.regions.get(rid).is_some_and(|r| {
                        r.holder.as_ref().and_then(Value::as_str) == Some(loser_s.as_str())
                    })
                })
                .or_else(|| {
                    db.regions
                        .iter()
                        .find(|(_, r)| {
                            r.holder.as_ref().and_then(Value::as_str) == Some(loser_s.as_str())
                        })
                        .map(|(rid, _)| rid)
                });
            if let Some(rid) = transfer_rid
                && let Some(reg) = db.regions.get_mut(rid)
            {
                let rid_s = rid.to_string();
                reg.holder = Some(Value::String(victor_s.clone()));
                for (_, pl) in db.places.iter_mut() {
                    if pl.region_id.as_deref() == Some(rid_s.as_str())
                        && pl.holder.as_ref().and_then(Value::as_str) == Some(loser_s.as_str())
                    {
                        pl.holder = Some(Value::String(victor_s.clone()));
                    }
                    if pl.region_id.as_deref() == Some(rid_s.as_str())
                        && pl.territory.as_ref().and_then(Value::as_str) == Some(loser_s.as_str())
                    {
                        pl.territory = Some(Value::String(victor_s.clone()));
                    }
                }
                if let Some(ls) = db.sects.get_mut(loser) {
                    ls.regions.retain(|r| r != &rid_s);
                }
                if let Some(vs) = db.sects.get_mut(victor)
                    && !vs.regions.contains(&rid_s)
                {
                    vs.regions.push(rid_s.clone());
                }
                // Reattach market region entry if loser's market served this region.
                reattach_single_region_market(db, &loser_s, &victor_s, &rid_s);
                // Notify great projects of conquest without overwriting founder_sect_id.
                let place_ids: Vec<String> = db
                    .places
                    .iter()
                    .filter(|(_, pl)| pl.region_id.as_deref() == Some(rid_s.as_str()))
                    .map(|(_, pl)| pl.id.clone())
                    .collect();
                for pid_s in place_ids {
                    crate::provinces::great_projects::on_holder_changed(
                        db, &pid_s, &loser_s, &victor_s, true,
                    );
                }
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

    // Reattach any regions belonging to the fallen sect's market to an active market.
    reattach_fallen_sect_markets(db, &def_s, &vic_s);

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
                text: format!("{def_name} has fallen."),
                news: Some(true),
                people: vec![json!(def_s), json!(vic_s)],
                data: Some(json!({
                    "category": "sects",
                    "sect_id": def_s,
                    "conquered_by": vic_s,
                    "text_vi": format!("{def_name} diệt vong."),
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
    let (text, text_vi) = match pick {
        0 => (
            format!("{a_name} beat war drums against {d_name} ({goal})."),
            format!("{a_name} nổi trống khai chiến với {d_name} ({goal})."),
        ),
        1 => (
            format!("{a_name} crossed borders and declared war on {d_name}."),
            format!("{a_name} vượt biên giới, tuyên chiến cùng {d_name}."),
        ),
        2 => (
            format!("{a_name} recalled envoys and challenged {d_name} to open war."),
            format!("{a_name} triệu hồi sứ giả, phát động chiến tranh với {d_name}."),
        ),
        _ => (
            format!("{a_name} reopened old feuds and struck {d_name}."),
            format!("{a_name} khơi lại cựu oán, xuất binh đánh {d_name}."),
        ),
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
                    "text_vi": text_vi,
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
    let (text, text_vi) = match pick {
        0 => (
            format!("{v_name} sealed peace in {year}; {l_name} ended the war."),
            format!("{v_name} ký hòa ước năm {year}; {l_name} đình chiến."),
        ),
        1 => (
            format!("{l_name} conceded peace terms to {v_name} as bells rang ({year})."),
            format!("{l_name} nhượng bộ điều khoản hòa bình với {v_name} năm {year}."),
        ),
        2 => (
            format!("{v_name} and {l_name} closed hostilities under a truce ({year})."),
            format!("{v_name} cùng {l_name} bãi binh lập minh ước đình chiến ({year})."),
        ),
        _ => (
            format!("{year} closed with {v_name} forcing peace upon {l_name}."),
            format!("Năm {year}, {v_name} buộc {l_name} chấp nhận nghị hòa."),
        ),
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
                    "text_vi": text_vi,
                })),
                ..EventRecord::default()
            },
        );
    }
}

/// Default truce duration in seasons matching v1 `sect_politics.gd:1637` (`16` = 4 years).
pub const DEFAULT_TRUCE_SEASONS: i64 = 16;

fn set_relation_pair(db: &mut WorldDb, a: SectId, b: SectId, rel: &str) {
    let bs = b.to_string();
    let as_ = a.to_string();
    let update_side = |s: &mut sim_data::SectRecord, other: &str| {
        let mut m = match s.relation.take() {
            Some(Value::Object(m)) => m,
            _ => Map::new(),
        };
        m.insert(other.to_owned(), Value::String(rel.to_owned()));
        s.relation = Some(Value::Object(m));
        if rel == "truce" {
            let mut tr = match s.truce.take() {
                Some(Value::Object(tm)) => tm,
                _ => Map::new(),
            };
            tr.insert(other.to_owned(), Value::from(DEFAULT_TRUCE_SEASONS));
            s.truce = Some(Value::Object(tr));
        } else if let Some(Value::Object(tm)) = s.truce.as_mut() {
            tm.remove(other);
        }
    };
    if let Some(sa) = db.sects.get_mut(a) {
        update_side(sa, &bs);
    }
    if let Some(sb) = db.sects.get_mut(b) {
        update_side(sb, &as_);
    }
}

fn remove_active_war(db: &mut WorldDb, a: SectId, b: SectId) {
    let (as_, bs) = (a.to_string(), b.to_string());
    let Some(wm) = db.world.w_wars.as_mut() else {
        return;
    };
    if let Some(Value::Array(arr)) = wm.get_mut("wars") {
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
    let Some(Value::Array(arr)) = wm.get_mut("wars") else {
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

fn reattach_single_region_market(db: &mut WorldDb, old_sid: &str, new_sid: &str, rid_s: &str) {
    let old_mk = format!("mk:{old_sid}");
    let target_mk = pick_active_market_for(db, new_sid, old_sid);
    let Some(tmk) = target_mk else {
        return;
    };
    if tmk == old_mk {
        return;
    }
    let removed = if let Some(m) = db.markets.get_mut(&old_mk) {
        remove_region_from_market(m, rid_s)
    } else {
        false
    };
    if removed && let Some(tm) = db.markets.get_mut(&tmk) {
        add_region_to_market(tm, rid_s);
    }
}

fn reattach_fallen_sect_markets(db: &mut WorldDb, fallen_sid: &str, victor_sid: &str) {
    let old_mk = format!("mk:{fallen_sid}");
    let Some(target_mk) = pick_active_market_for(db, victor_sid, fallen_sid) else {
        return;
    };
    if target_mk == old_mk {
        return;
    }
    let orphaned_regs: Vec<String> = if let Some(m) = db.markets.get_mut(&old_mk) {
        match m.fields.get_mut("regions") {
            Some(Value::Object(obj)) => {
                let keys: Vec<String> = obj.keys().cloned().collect();
                obj.clear();
                keys
            }
            Some(Value::Array(arr)) => {
                let keys: Vec<String> = arr
                    .iter()
                    .filter_map(Value::as_str)
                    .map(str::to_owned)
                    .collect();
                arr.clear();
                keys
            }
            _ => Vec::new(),
        }
    } else {
        Vec::new()
    };
    if !orphaned_regs.is_empty()
        && let Some(tm) = db.markets.get_mut(&target_mk)
    {
        for rid in orphaned_regs {
            add_region_to_market(tm, &rid);
        }
    }
}

fn pick_active_market_for(db: &WorldDb, preferred_sid: &str, exclude_sid: &str) -> Option<String> {
    let pref_mk = format!("mk:{preferred_sid}");
    if preferred_sid != exclude_sid
        && db.markets.contains_key(&pref_mk)
        && preferred_sid
            .parse::<SectId>()
            .ok()
            .and_then(|sid| db.sects.get(sid))
            .is_some_and(|s| s.status.as_deref() == Some("active"))
    {
        return Some(pref_mk);
    }
    for (mk, m) in db.markets.iter() {
        if !mk.starts_with("mk:") {
            continue;
        }
        let msid = m
            .fields
            .get("sect_id")
            .and_then(Value::as_str)
            .unwrap_or("");
        if msid.is_empty() || msid == exclude_sid {
            continue;
        }
        if msid
            .parse::<SectId>()
            .ok()
            .and_then(|sid| db.sects.get(sid))
            .is_some_and(|s| s.status.as_deref() == Some("active"))
        {
            return Some(mk.clone());
        }
    }
    None
}

fn remove_region_from_market(m: &mut sim_data::MarketRecord, rid_s: &str) -> bool {
    match m.fields.get_mut("regions") {
        Some(Value::Object(obj)) => obj.remove(rid_s).is_some(),
        Some(Value::Array(arr)) => {
            let before = arr.len();
            arr.retain(|v| v.as_str() != Some(rid_s));
            arr.len() < before
        }
        _ => false,
    }
}

fn add_region_to_market(m: &mut sim_data::MarketRecord, rid_s: &str) {
    match m.fields.get_mut("regions") {
        Some(Value::Object(obj)) => {
            obj.entry(rid_s.to_owned()).or_insert_with(|| json!({}));
        }
        Some(Value::Array(arr)) => {
            if !arr.iter().any(|v| v.as_str() == Some(rid_s)) {
                arr.push(Value::String(rid_s.to_owned()));
            }
        }
        _ => {
            let mut obj = Map::new();
            obj.insert(rid_s.to_owned(), json!({}));
            m.fields.insert("regions".to_owned(), Value::Object(obj));
        }
    }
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
