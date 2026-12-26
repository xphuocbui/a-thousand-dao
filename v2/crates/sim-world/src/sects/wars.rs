//! Sect wars, conquest, diplomacy actions, and fall handling.
//!
//! CRITICAL (Mutation Bug #6, commit `64b8fa496`):
//! On conquest fall (`check_fall`), surviving loyalist NPCs MUST remain attached to the
//! fallen sect (`sect_id` untouched!) so they drift naturally over subsequent seasons in
//! `politics::tick_fallen_loyalist_drift`.

#[path = "wars_diplomacy.rs"]
mod wars_diplomacy;
#[path = "wars_log.rs"]
mod wars_log;
#[path = "wars_resolve.rs"]
mod wars_resolve;
#[path = "wars_state.rs"]
mod wars_state;

pub use self::wars_diplomacy::{
    DiplomacyAction, diplomacy_action, diplomacy_action_gated, diplomacy_action_gated_with_gd,
    diplomacy_action_with_gd,
};
pub use self::wars_resolve::{
    resolve_wars, resolve_wars_with_stats, resolve_wars_with_stats_cfg,
    resolve_wars_with_stats_cfg_seeded, war_defense_mult, war_defense_mult_for,
};
pub use self::wars_state::DEFAULT_TRUCE_SEASONS;
use self::wars_state::{
    push_sect_war, remove_active_war, remove_sect_war, set_relation_pair, year_hint,
};

use serde_json::{Value, json};
use sim_core::{EventId, PersonId, PlaceId, SectId, SimResult};
use sim_data::EventRecord;
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};

pub(crate) use self::wars_log::reattach_fallen_sect_markets as reattach_fallen_markets;
use self::wars_log::{
    log_war_ended, log_war_failed, open_war_log, reattach_fallen_sect_markets,
    reattach_single_region_market, shift_attitude,
};
pub(crate) use self::wars_state::remove_sect_war as wars_state_remove_war;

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

/// Scales pair war odds by Storyteller `war_mult` (inverse scaling matching `sect_politics.gd:2754`).
#[must_use]
pub fn effective_war_odds(pair_odds: f64, war_mult: f64) -> f64 {
    if (war_mult - 1.0).abs() <= 1e-9 {
        pair_odds
    } else {
        (pair_odds / war_mult.max(0.25)).max(0.45)
    }
}

pub(super) fn goal_kind_of(v: &Value) -> &str {
    v.get("goal")
        .and_then(Value::as_str)
        .or_else(|| {
            v.get("goal")
                .and_then(Value::as_object)
                .and_then(|go| go.get("kind"))
                .and_then(Value::as_str)
        })
        .unwrap_or("region")
}

/// Opens a war between `attacker` and `defender` inside `db.world.w_wars`.
/// Ignores duplicate active war pairs and records symmetric `last_war_year` timestamps
/// so scripted and AI war declarations share one cooldown ledger.
pub fn open_war(db: &mut WorldDb, war: &WarRecord) {
    open_war_with_backer(db, war, None);
}

/// Opens a war between `attacker` and `defender`, persisting an optional `"backer"` sect ID
/// for vassal rebellions (`RC6-03-P2-20`). Returns `true` iff a new war was opened (`RC3B-P2-03`).
pub fn open_war_with_backer(db: &mut WorldDb, war: &WarRecord, backer: Option<SectId>) -> bool {
    if war.attacker == war.defender {
        return false;
    }
    let a_active = db
        .sects
        .get(war.attacker)
        .is_some_and(|s| s.status.as_deref() == Some("active"));
    let d_active = db
        .sects
        .get(war.defender)
        .is_some_and(|s| s.status.as_deref() == Some("active"));
    if !a_active || !d_active {
        return false;
    }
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
        return false;
    }
    if let Some(sa) = db.sects.get_mut(war.attacker) {
        sa.extras.insert(
            format!("last_war_year:{d_s}"),
            Value::from(i64::from(war.started_year)),
        );
        push_sect_war(sa, &d_s);
    }
    if let Some(sb) = db.sects.get_mut(war.defender) {
        sb.extras.insert(
            format!("last_war_year:{a_s}"),
            Value::from(i64::from(war.started_year)),
        );
        push_sect_war(sb, &a_s);
    }
    let wars_map = db.world.w_wars.get_or_insert_with(Default::default);
    let mut list = match wars_map.get("wars") {
        Some(Value::Array(arr)) => arr.clone(),
        _ => Vec::new(),
    };
    let mut entry = json!({
        "a": a_s,
        "d": d_s,
        "goal": war.goal,
        "target_region": war.target_region,
        "warscore": war.warscore,
        "goal_threshold": war.goal_threshold,
        "start_year": war.started_year,
        "start_season": war.started_season,
        "started_year": war.started_year,
        "started_season": war.started_season,
    });
    if let Some(bk) = backer
        && let Some(obj) = entry.as_object_mut()
    {
        obj.insert("backer".to_owned(), Value::String(bk.to_string()));
    }
    list.push(entry);
    wars_map.insert("wars".to_owned(), Value::Array(list));
    open_war_log(db, war, year_hint(war), war.started_season);
    set_relation_pair(db, war.attacker, war.defender, "war");
    true
}

/// Concludes a war with `victor` defeating `loser`, honoring stored `goal`, direction, and target
/// (`"region"`, `"site"`, `"vassal"`, `"rebellion"`, `"compact_enforce"`, `"border_clash"`).
/// Calls [`check_fall`] ONLY in the `"region"` branch (`v1:sect_politics.gd:3357`).
pub fn conclude_war(
    db: &mut WorldDb,
    victor: SectId,
    loser: SectId,
    year: i32,
    season: u32,
) -> SimResult<bool> {
    let loser_s = loser.to_string();
    let victor_s = victor.to_string();
    // Look up stored war metadata before removing the war entry.
    let war_meta = db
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
                    let g = goal_kind_of(v).to_owned();
                    let non_empty =
                        |k: &str| v.get(k).and_then(Value::as_str).filter(|s| !s.is_empty());
                    let tr = non_empty("goal_id")
                        .or_else(|| non_empty("target_region"))
                        .or_else(|| non_empty("target_vassal"))
                        .or_else(|| {
                            v.get("goal")
                                .and_then(Value::as_object)
                                .and_then(|go| go.get("id"))
                                .and_then(Value::as_str)
                                .filter(|s| !s.is_empty())
                        })
                        .map(str::to_owned);
                    let backer = v
                        .get("backer")
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned);
                    let defender_won = wd == victor_s && wa == loser_s;
                    Some((g, tr, backer, defender_won))
                } else {
                    None
                }
            })
        });
    // Missing active war is a strict no-op (`RC6-03-P1-20`): never annex regions without a war.
    let Some((goal, target_id_opt, backer_opt, defender_won)) = war_meta else {
        return Ok(false);
    };

    // If the defender defeated an offensive attacker, route through defensive failure rather
    // than letting the defender execute the attacker's conquest goal.
    if defender_won {
        conclude_war_failed(db, loser, victor, &goal, year, season);
        return Ok(false);
    }

    let mut did_fall = false;
    match goal.as_str() {
        "rebellion" => {
            let mut new_lord = backer_opt.filter(|b| {
                b != &loser_s
                    && b.parse::<SectId>()
                        .ok()
                        .and_then(|sid| db.sects.get(sid))
                        .is_some_and(|s| s.status.as_deref() == Some("active"))
            });
            if new_lord.is_none() {
                let mut best_att = f64::NEG_INFINITY;
                let mut best_sid: Option<String> = None;
                for (sid, s) in db.sects.iter() {
                    if sid == loser
                        || sid == victor
                        || s.status.as_deref() != Some("active")
                        || s.kind.as_deref() != Some("great")
                    {
                        continue;
                    }
                    let att = s
                        .attitude
                        .as_ref()
                        .and_then(|m| m.get(&victor_s))
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0);
                    if att > best_att {
                        best_att = att;
                        best_sid = Some(sid.to_string());
                    }
                }
                new_lord = best_sid;
            }
            if let Some(vs) = db.sects.get_mut(victor) {
                if let Some(nl) = new_lord {
                    vs.lord_id = Some(nl);
                    vs.loyalty = Some(50.0);
                    vs.loyalty_state = Some(Value::String("restless".to_owned()));
                } else {
                    vs.lord_id = None;
                    vs.loyalty = None;
                    vs.loyalty_state = Some(Value::String("independent".to_owned()));
                }
            }
        }
        "compact_enforce" => {
            // Compact enforcement takes zero land; imposes fine (20% of treasury), resets breach,
            // and forces truce on loser's other conquest wars.
            if let Some(ls) = db.sects.get_mut(loser) {
                ls.compact_breach = Some(0.0);
            }
            let forced_opps: Vec<SectId> = db
                .world
                .w_wars
                .as_ref()
                .and_then(|m| m.get("wars"))
                .and_then(Value::as_array)
                .map(|arr| {
                    arr.iter()
                        .filter_map(|v| {
                            let wa = v.get("a").and_then(Value::as_str).unwrap_or("");
                            let wd = v.get("d").and_then(Value::as_str).unwrap_or("");
                            let g = goal_kind_of(v);
                            if wa == loser_s
                                && wd != victor_s
                                && matches!(g, "site" | "vassal" | "region")
                            {
                                wd.parse::<SectId>().ok()
                            } else {
                                None
                            }
                        })
                        .collect()
                })
                .unwrap_or_default();
            for opp in forced_opps {
                remove_active_war(db, loser, opp);
                set_relation_pair(db, loser, opp, "truce");
            }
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
        "border_clash" => {
            let bal = db.ledger.balance(&Holder::Sect(loser)).max(0.0);
            let fine = bal * 0.05;
            if fine > 0.0 {
                let _ = db.ledger.transfer(
                    &Holder::Sect(loser),
                    &Holder::Sect(victor),
                    fine,
                    &MoneyCause::Moved("border_indemnity".to_owned()),
                );
            }
        }
        "vassal" => {
            // Transfer the targeted minor vassal (`goal.id` / `target_id`) from `loser` to `victor`.
            // Do NOT vassalize `loser` itself unless `target_id` explicitly targets `loser`.
            let target_vassal = target_id_opt
                .as_deref()
                .and_then(|s| s.parse::<SectId>().ok())
                .or_else(|| {
                    db.sects
                        .get(loser)
                        .is_some_and(|ls| ls.kind.as_deref() != Some("great"))
                        .then_some(loser)
                });
            if let Some(vsid) = target_vassal {
                let victor_active = db.sects.get(victor).is_some_and(|vs| {
                    vs.status.as_deref() == Some("active") && vs.kind.as_deref() == Some("great")
                });
                let would_cycle = db
                    .sects
                    .get(victor)
                    .is_some_and(|vs| vs.lord_id.as_deref() == Some(vsid.to_string().as_str()));
                let vassal_ok = db.sects.get(vsid).is_some_and(|vs| {
                    vs.status.as_deref() == Some("active")
                        && vs.kind.as_deref() != Some("great")
                        && (vs.lord_id.as_deref() == Some(loser_s.as_str()) || vsid == loser)
                });
                if vsid != victor
                    && victor_active
                    && !would_cycle
                    && vassal_ok
                    && let Some(vs) = db.sects.get_mut(vsid)
                {
                    vs.lord_id = Some(victor_s.clone());
                    vs.loyalty = Some(50.0);
                    vs.loyalty_state = Some(Value::String("restless".to_owned()));
                }
            }
        }
        "site" => {
            // Transfer ONLY the targeted site place; never fall through to full-region annexation.
            if let Some(site_id) = target_id_opt.as_deref() {
                let found: Option<(PlaceId, String)> = db
                    .places
                    .iter()
                    .find(|(_, pl)| {
                        pl.id == site_id
                            && (pl.holder.as_ref().and_then(Value::as_str)
                                == Some(loser_s.as_str())
                                || pl.territory.as_ref().and_then(Value::as_str)
                                    == Some(loser_s.as_str()))
                    })
                    .map(|(pid, pl)| (pid, pl.id.clone()));
                if let Some((pid, pid_s)) = found {
                    if let Some(pl) = db.places.get_mut(pid) {
                        pl.holder = Some(Value::String(victor_s.clone()));
                        pl.territory = Some(Value::String(victor_s.clone()));
                        if let Some(Value::Object(site)) = pl.site.as_mut() {
                            site.insert("spoils".to_owned(), Value::from(8));
                        }
                    }
                    crate::provinces::great_projects::on_holder_changed(
                        db, &pid_s, &loser_s, &victor_s, true,
                    );
                }
            }
        }
        _ => {
            // `"region"` (and legacy fallback): transfer targeted or first held region and check fall.
            let transfer_rid = target_id_opt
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
                let mut moved_place_ids = Vec::new();
                for (_, pl) in db.places.iter_mut() {
                    if pl.region_id.as_deref() != Some(rid_s.as_str()) {
                        continue;
                    }
                    let mut touched = false;
                    if pl.holder.as_ref().and_then(Value::as_str) == Some(loser_s.as_str()) {
                        pl.holder = Some(Value::String(victor_s.clone()));
                        touched = true;
                    }
                    if pl.territory.as_ref().and_then(Value::as_str) == Some(loser_s.as_str()) {
                        pl.territory = Some(Value::String(victor_s.clone()));
                        touched = true;
                    }
                    if touched {
                        moved_place_ids.push(pl.id.clone());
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
                reattach_single_region_market(db, &loser_s, &victor_s, &rid_s);
                for pid_s in moved_place_ids {
                    crate::provinces::great_projects::on_holder_changed(
                        db, &pid_s, &loser_s, &victor_s, true,
                    );
                }
            }
            did_fall = check_fall(db, loser, victor, year, season)?;
        }
    }
    let breach_add = match goal.as_str() {
        "site" => 1.0,
        "vassal" => 1.5,
        "region" => 2.0,
        _ => 0.0,
    };
    if breach_add > 0.0
        && let Some(vs) = db.sects.get_mut(victor)
        && vs.kind.as_deref() == Some("great")
    {
        vs.compact_breach = Some(vs.compact_breach.unwrap_or(0.0) + breach_add);
    }
    super::wars_ledger::archive_active_war(
        db,
        (victor, loser),
        Some(victor),
        &goal,
        "won",
        (year, season),
    );
    remove_active_war(db, victor, loser);
    if !did_fall {
        set_relation_pair(db, victor, loser, "truce");
    }
    log_war_ended(db, victor, loser, year, season);
    Ok(did_fall)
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
    if db
        .sects
        .get(defender)
        .is_none_or(|d| d.status.as_deref() != Some("active"))
    {
        return Ok(false);
    }
    let def_s = defender.to_string();
    let has_region = db
        .regions
        .iter()
        .any(|(_, r)| r.holder.as_ref().and_then(Value::as_str) == Some(def_s.as_str()));
    if has_region {
        return Ok(false);
    }
    let vic_s = victor.to_string();
    let mut moved_places = Vec::new();
    for (_, pl) in db.places.iter_mut() {
        let mut changed = false;
        if pl.holder.as_ref().and_then(Value::as_str) == Some(def_s.as_str()) {
            pl.holder = Some(Value::String(vic_s.clone()));
            changed = true;
        }
        if pl.territory.as_ref().and_then(Value::as_str) == Some(def_s.as_str()) {
            pl.territory = Some(Value::String(vic_s.clone()));
        }
        if changed {
            moved_places.push(pl.id.clone());
        }
    }
    for pid_s in moved_places {
        crate::provinces::great_projects::on_holder_changed(db, &pid_s, &def_s, &vic_s, true);
    }
    // Remove all remaining active wars involving the fallen sect and reset surviving opponents to peace.
    let mut cleared_opps: Vec<SectId> = Vec::new();
    if let Some(Value::Array(arr)) = db.world.w_wars.as_mut().and_then(|m| m.get_mut("wars")) {
        arr.retain(|v| {
            let wa = v.get("a").and_then(Value::as_str).unwrap_or("");
            let wd = v.get("d").and_then(Value::as_str).unwrap_or("");
            if wa == def_s {
                if let Ok(opp) = wd.parse::<SectId>() {
                    cleared_opps.push(opp);
                }
                false
            } else if wd == def_s {
                if let Ok(opp) = wa.parse::<SectId>() {
                    cleared_opps.push(opp);
                }
                false
            } else {
                true
            }
        });
    }
    for opp in cleared_opps {
        if let Some(os) = db.sects.get_mut(opp) {
            remove_sect_war(os, &def_s);
            if let Some(Value::Object(rel)) = os.relation.as_mut()
                && rel.get(&def_s).and_then(Value::as_str) == Some("war")
            {
                rel.insert(def_s.clone(), Value::String("peace".to_owned()));
            }
            if let Some(Value::Object(tr)) = os.truce.as_mut() {
                tr.remove(&def_s);
            }
        }
    }
    // Reassign active vassals to victor ONLY when victor is a great sect (`RC6-03-P2-24`);
    // otherwise release them to independent status so minor sects never acquire vassals.
    let victor_is_great = db
        .sects
        .get(victor)
        .is_some_and(|s| s.kind.as_deref() == Some("great"));
    let vassals: Vec<SectId> = db
        .sects
        .iter()
        .filter(|(sid, s)| {
            *sid != victor
                && s.lord_id.as_deref() == Some(def_s.as_str())
                && s.status.as_deref() == Some("active")
        })
        .map(|(sid, _)| sid)
        .collect();
    for vid in vassals {
        if let Some(vs) = db.sects.get_mut(vid) {
            if victor_is_great {
                vs.lord_id = Some(vic_s.clone());
            } else {
                vs.lord_id = None;
                vs.loyalty = None;
                vs.loyalty_state = Some(Value::String("independent".to_owned()));
            }
        }
    }
    if let Some(vs) = db.sects.get_mut(victor)
        && vs.lord_id.as_deref() == Some(def_s.as_str())
    {
        vs.lord_id = None;
        vs.loyalty = None;
        vs.loyalty_state = Some(Value::String("independent".to_owned()));
    }

    // CRITICAL (Mutation Bug #6, commit 64b8fa496):
    // Keep surviving loyalist NPCs attached (`sect_id` stays `defender`). Do NOT detach them here!
    let abs_season = i64::from(year) * 4 + i64::from(season);
    let mut def_name = def_s.clone();
    let mut hq_place_id = String::new();
    if let Some(d) = db.sects.get_mut(defender) {
        def_name = d.name.clone();
        hq_place_id = d.hq_place_id.clone().unwrap_or_default();
        d.status = Some("fallen".to_owned());
        d.state = Some("fallen".to_owned());
        d.wars = Some(Value::Array(Vec::new()));
        d.fell_year = Some(i64::from(year));
        d.extras
            .insert("fell_season".to_owned(), Value::from(i64::from(season)));
        d.extras
            .insert("fell_abs_season".to_owned(), Value::from(abs_season));
        d.extras
            .insert("conquered_by".to_owned(), Value::String(vic_s.clone()));
    }
    // Wire HQ ruin hook (`RC6-03-P2-24`, `sect_politics.gd:3648`): mark HQ as scarred landmark
    // and enqueue sect-fall ruin metadata for `DynamicAgesEngine` without circular crate coupling.
    if !hq_place_id.is_empty()
        && let Ok(hq_pid) = hq_place_id.parse::<PlaceId>()
        && let Some(hq) = db.places.get_mut(hq_pid)
    {
        hq.extras.insert(
            "ruin_status".to_owned(),
            Value::String("scarred_landmark".to_owned()),
        );
        hq.extras.insert(
            "ruin_origin".to_owned(),
            Value::String("sect_fall".to_owned()),
        );
        hq.extras
            .insert("ruin_year".to_owned(), Value::from(i64::from(year)));
        hq.extras
            .insert("ruin_season".to_owned(), Value::from(i64::from(season)));
        hq.extras
            .insert("ruin_source_sect".to_owned(), Value::String(def_s.clone()));
        hq.extras
            .insert("ruin_conqueror".to_owned(), Value::String(vic_s.clone()));
    }
    sanitize_fallen_roster(db, defender);

    // Reattach any regions belonging to the fallen sect's market to an active market.
    reattach_fallen_sect_markets(db, &def_s, &vic_s);

    // Transfer 50% of remaining treasury to victor, sweep remainder to victor's stash (burning
    // only any amount that cannot be moved), matching v1 `sect_politics.gd:3666-3674`.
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
            let victor_has_mk = db
                .markets
                .get(&format!("mk:{vic_s}"))
                .is_some_and(|m| m.fields.get("detached").and_then(Value::as_bool) != Some(true));
            let moved_stash = if victor_has_mk {
                db.ledger
                    .transfer(
                        &Holder::Sect(defender),
                        &Holder::Stash(MarketKey(vic_s.clone())),
                        rem,
                        &MoneyCause::Moved("sect_shatter".to_owned()),
                    )
                    .unwrap_or(0.0)
            } else {
                0.0
            };
            let burn_rem = (rem - moved_stash).max(0.0);
            if burn_rem > 0.0 {
                let _ = db.ledger.burn(
                    &Holder::Sect(defender),
                    burn_rem,
                    &MoneyCause::Custom("sect_shatter".to_owned()),
                )?;
            }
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

/// Failed attacker outcome matching v1 `sect_politics.gd:3446-3495`: no territory, vassalage, or
/// fine is taken from the attacker; instead it loses 1 military level (or rebel loyalty if
/// `goal == "rebellion"`), takes defender attitude penalty (`failed_attitude = 10`), and enters truce.
pub fn conclude_war_failed(
    db: &mut WorldDb,
    attacker: SectId,
    defender: SectId,
    goal: &str,
    year: i32,
    season: u32,
) {
    let rebellion = goal == "rebellion";
    if rebellion {
        if let Some(sa) = db.sects.get_mut(attacker) {
            let loy = 40.0;
            sa.loyalty = Some(loy);
            let has_lord = sa.lord_id.as_deref().is_some_and(|l| !l.is_empty());
            sa.loyalty_state = Some(Value::String(
                crate::sects::politics::loyalty_state(loy, has_lord).to_owned(),
            ));
        }
    } else {
        wars_resolve::drop_military_level(db, attacker);
        shift_attitude(db, defender, attacker, -10.0);
    }
    super::wars_ledger::archive_active_war(
        db,
        (attacker, defender),
        Some(defender),
        goal,
        "failed",
        (year, season),
    );
    remove_active_war(db, attacker, defender);
    set_relation_pair(db, attacker, defender, "truce");
    log_war_failed(db, attacker, defender, rebellion, year, season);
}
