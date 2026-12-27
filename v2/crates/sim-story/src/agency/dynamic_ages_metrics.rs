//! Pure world-state telemetry metric readers extracted from `agency::dynamic_ages_telemetry`
//! (`RC16-4B-P1-11` market price index from `classes[*]["p"]`, war/pact/qi/lineage summaries).

use serde_json::Value;
use sim_core::{OrdMap, SectId};
use sim_state::WorldDb;

/// Live active-war metrics (`active_wars`, `recent_wars_5y`, `demon_war_share`).
#[derive(Debug, Default, Clone, Copy)]
pub(super) struct WarMetrics {
    pub active_wars: usize,
    pub recent_wars_5y: usize,
    pub demon_war_share: f64,
}

/// Counts active wars, recent wars started/ended within the last 5 years (across both active
/// `w_wars` and concluded `w_world_ledgers["wars"]`), and demon-sect war share (`RC15-4B-P2-02`).
pub(super) fn collect_war_metrics(
    db: &WorldDb,
    year: i32,
    ledgers: Option<&OrdMap<String, Value>>,
) -> WarMetrics {
    let eff = ledgers.or(db.world.w_world_ledgers.as_ref());
    let tables = [
        (
            db.world
                .w_wars
                .as_ref()
                .and_then(|m| m.get("wars"))
                .and_then(Value::as_array),
            false,
        ),
        (
            eff.and_then(|l| l.get("wars")).and_then(Value::as_array),
            true,
        ),
    ];
    let demon_keys = [
        "attacker_id",
        "defender_id",
        "attacker",
        "defender",
        "side_a",
        "side_b",
        "a",
        "b",
        "d",
    ];
    let (mut active, mut recent, mut demon) = (0usize, 0usize, 0usize);
    let mut seen_ids: OrdMap<String, ()> = OrdMap::new();
    let in_win = |y: i64| y >= i64::from(year - 5) && y <= i64::from(year);
    for (arr_opt, from_ledger) in tables {
        for obj in arr_opt.into_iter().flatten().filter_map(Value::as_object) {
            let wid = obj.get("id").and_then(Value::as_str).unwrap_or("");
            if !wid.is_empty() && seen_ids.contains_key(wid) {
                continue;
            }
            if !wid.is_empty() {
                seen_ids.insert(wid.to_owned(), ());
            }
            let status = obj
                .get("status")
                .and_then(Value::as_str)
                .unwrap_or(if from_ledger { "ended" } else { "active" });
            if !from_ledger && !matches!(status, "ended" | "peace" | "closed" | "resolved") {
                active += 1;
                if demon_keys
                    .iter()
                    .filter_map(|k| obj.get(*k).and_then(Value::as_str))
                    .any(|raw| {
                        raw.parse::<SectId>()
                            .ok()
                            .and_then(|sid| db.sects.get(sid))
                            .is_some_and(|s| {
                                matches!(
                                    s.alignment.as_deref(),
                                    Some("demonic" | "demon" | "ma" | "evil")
                                )
                            })
                    })
                {
                    demon += 1;
                }
            }
            let sy = first_i64(obj, &["started_year", "start_year", "year"])
                .or_else(|| first_i64(obj, &["started_season", "start_season"]).map(|s| s / 4));
            let ey = first_i64(obj, &["end_year"])
                .or_else(|| first_i64(obj, &["end_season"]).map(|s| s / 4));
            if sy.is_some_and(in_win) || ey.is_some_and(in_win) {
                recent += 1;
            }
        }
    }
    WarMetrics {
        active_wars: active,
        recent_wars_5y: recent,
        demon_war_share: if active > 0 {
            (demon as f64) / (active as f64)
        } else {
            0.0
        },
    }
}

fn first_i64(obj: &serde_json::Map<String, Value>, keys: &[&str]) -> Option<i64> {
    keys.iter()
        .find_map(|k| obj.get(*k).and_then(Value::as_i64))
}

/// Counts unique bilateral sect pacts (`sid_a < sid_b`).
pub(super) fn count_unique_pacts(db: &WorldDb) -> usize {
    let mut count = 0usize;
    for (_, s) in db.sects.iter() {
        let Some(rel) = s.relation.as_ref().and_then(Value::as_object) else {
            continue;
        };
        for (other, v) in rel {
            if v.as_str() == Some("pact") && s.id.as_str() < other.as_str() {
                count += 1;
            }
        }
    }
    count
}

/// Computes live average world Qi ratio across places (`1.0` when unset).
/// Reads `qi["ratio"]`, falling back to `cur / base` (`RC6-04-P1-38`).
#[must_use]
pub fn avg_world_qi_ratio(db: &WorldDb) -> f64 {
    let mut sum = 0.0_f64;
    let mut cnt = 0usize;
    for (_, pl) in db.places.iter() {
        let qi_obj = pl.qi.as_ref().and_then(Value::as_object);
        let ratio = qi_obj
            .and_then(|q| q.get("ratio").and_then(Value::as_f64))
            .or_else(|| {
                let cur = qi_obj
                    .and_then(|q| q.get("density").and_then(Value::as_f64))
                    .or(pl.density)?;
                let base = qi_obj
                    .and_then(|q| {
                        q.get("base_density")
                            .or_else(|| q.get("land_density"))
                            .or_else(|| q.get("base"))
                            .and_then(Value::as_f64)
                    })
                    .or_else(|| pl.extras.get("base_density").and_then(Value::as_f64))?;
                (base > 1e-6).then_some(cur / base)
            });
        if let Some(r) = ratio
            && r.is_finite()
            && r >= 0.0
        {
            sum += r;
            cnt += 1;
        }
    }
    if cnt > 0 {
        (sum / cnt as f64).clamp(0.40, 1.60)
    } else {
        1.0
    }
}

/// Computes live average market basket price index across active non-detached `mk:*` markets
/// (`RC16-4B-P1-11`, oracle `dynamic_ages_engine.gd:2960-2972`).
///
/// Averages every finite positive `m.fields["classes"][cid]["p"]` entry across active markets,
/// falling back to legacy scalar `price_idx` / `price_index` only when `classes` is absent.
#[must_use]
pub fn avg_market_price_idx(db: &WorldDb) -> f64 {
    let mut sum = 0.0_f64;
    let mut cnt = 0usize;
    for (mk_id, m) in db.markets.iter() {
        if !mk_id.starts_with("mk:")
            || mk_id == "mk_links"
            || m.fields.get("detached").and_then(Value::as_bool) == Some(true)
        {
            continue;
        }
        if let Some(classes) = m.fields.get("classes").and_then(Value::as_object) {
            for c_val in classes.values() {
                if let Some(p) = c_val
                    .get("p")
                    .and_then(Value::as_f64)
                    .filter(|v| v.is_finite() && *v > 0.0)
                {
                    sum += p;
                    cnt += 1;
                }
            }
        } else if let Some(p) = m
            .fields
            .get("price_idx")
            .or_else(|| m.fields.get("price_index"))
            .and_then(Value::as_f64)
            .filter(|v| v.is_finite() && *v > 0.0)
        {
            sum += p;
            cnt += 1;
        }
    }
    if cnt > 0 {
        (sum / cnt as f64).clamp(0.50, 2.50)
    } else {
        1.0
    }
}

/// Counts ended wars won by `sect_str` within the last 20 years (`RC15-4B-P1-01`).
pub(super) fn count_recent_war_wins_20y(
    db: &WorldDb,
    sect_str: &str,
    ledgers: Option<&OrdMap<String, Value>>,
) -> Option<f64> {
    let eff_ledgers = ledgers.or(db.world.w_world_ledgers.as_ref());
    let cur_year = db
        .world
        .w_clock
        .as_ref()
        .and_then(|c| c.get("year"))
        .and_then(Value::as_i64)
        .or_else(|| {
            eff_ledgers
                .and_then(|l| l.get("annual_accum"))
                .and_then(|a| a.get("year"))
                .and_then(Value::as_i64)
        })
        .unwrap_or(1200);
    let (mut saw_table, mut wins) = (false, 0usize);
    let mut seen_ids: OrdMap<String, ()> = OrdMap::new();
    let tables = [
        eff_ledgers
            .and_then(|l| l.get("wars"))
            .and_then(Value::as_array),
        db.world
            .w_wars
            .as_ref()
            .and_then(|w| w.get("wars"))
            .and_then(Value::as_array),
    ];
    for arr in tables.into_iter().flatten() {
        saw_table = true;
        for w in arr {
            let Some(obj) = w.as_object() else { continue };
            let wid = obj.get("id").and_then(Value::as_str).unwrap_or("");
            if (!wid.is_empty() && seen_ids.contains_key(wid))
                || war_winner_sect_id(obj) != sect_str
            {
                continue;
            }
            let end_yr = obj
                .get("end_year")
                .or_else(|| obj.get("year"))
                .and_then(Value::as_i64)
                .or_else(|| obj.get("end_season").and_then(Value::as_i64).map(|s| s / 4))
                .unwrap_or(cur_year);
            if end_yr >= cur_year - 20 && end_yr <= cur_year {
                if !wid.is_empty() {
                    seen_ids.insert(wid.to_owned(), ());
                }
                wins += 1;
            }
        }
    }
    saw_table.then_some(wins as f64)
}

fn war_winner_sect_id(obj: &serde_json::Map<String, Value>) -> &str {
    if let Some(w) = obj
        .get("winner")
        .or_else(|| obj.get("winner_sect_id"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        return w;
    }
    let keys: &[&str] = match obj.get("outcome").and_then(Value::as_str).unwrap_or("") {
        "attacker_won" | "attacker_win" | "won" | "annex" => {
            &["attacker_id", "attacker", "side_a", "a"]
        }
        "defender_won" | "defender_win" | "failed" => {
            &["defender_id", "defender", "side_b", "d", "b"]
        }
        _ => return "",
    };
    keys.iter()
        .find_map(|k| {
            obj.get(*k)
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
        })
        .unwrap_or("")
}

/// Sums Dao Lineage `renown_points` (fallback `"renown"`) for `sect_str` (`RC15-4B-P1-01`).
pub(super) fn sum_lineage_renown_for_sect(
    db: &WorldDb,
    sect_str: &str,
    ledgers: Option<&OrdMap<String, Value>>,
) -> Option<f64> {
    let val = ledgers
        .or(db.world.w_world_ledgers.as_ref())
        .and_then(|l| l.get("dao_lineages"))?;
    let mut sum = 0.0_f64;
    let items: Vec<&Value> = match val {
        Value::Array(a) => a.iter().collect(),
        Value::Object(m) => m.values().collect(),
        _ => return None,
    };
    for obj in items.into_iter().filter_map(Value::as_object) {
        let sid = obj
            .get("sect_id")
            .or_else(|| obj.get("founder_sect_id"))
            .and_then(Value::as_str)
            .unwrap_or("");
        if sid == sect_str {
            let r = obj
                .get("renown_points")
                .or_else(|| obj.get("renown"))
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            if r.is_finite() && r > 0.0 {
                sum += r;
            }
        }
    }
    Some(sum)
}
