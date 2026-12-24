//! Permanent ruins, conserved delve salvage, and Formula F annual series downsampling.

use serde_json::{Map, Value, json};
use sim_core::{EventId, OrdMap, PersonId};
use sim_data::EventRecord;
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};

use super::{DynamicAgesConfig, RuinDelveResult, RuinFormResult};

/// Stamps a permanent ruin record and optionally diverts `divert_estate` into a conserved stash account.
pub fn form_ruin(
    db: &mut WorldDb,
    place_id: &str,
    kind: &str,
    year: i32,
    season: u32,
    source_person: Option<PersonId>,
    divert_estate: f64,
) -> RuinFormResult {
    let mut ledgers = ensure_ledgers(db);
    let mut ruins = ledgers
        .get("ruins")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let ruin_id = format!("ruin_{year}_{kind}_{}", ruins.len() + 1);
    let stash_key = format!("ruin:{ruin_id}");
    if divert_estate > 0.0
        && let Some(pid) = source_person
    {
        let move_amt = divert_estate.min(db.ledger.balance(&Holder::Npc(pid)));
        if move_amt > 0.0 {
            let _ = db.ledger.transfer(
                &Holder::Npc(pid),
                &Holder::Stash(MarketKey(stash_key.clone())),
                move_amt,
                &MoneyCause::Moved("ruin_stash".to_owned()),
            );
        }
    }
    ruins.push(json!({
        "id": ruin_id,
        "place_id": place_id,
        "kind": kind,
        "year": year,
        "season": season,
        "stash_acct": stash_key,
        "salvage_eligible": true,
        "delve_count": 0,
        "map_active": true,
    }));
    ledgers.insert("ruins".to_owned(), Value::Array(ruins));
    db.world.w_world_ledgers = Some(ledgers);
    let (text_vi, text_en) =
        sim_rules::text::ProseComposer::compose_ruin_formed(place_id, kind, year);
    let place_name = sim_state::parse_prefixed_id("l", place_id)
        .and_then(|pl| db.places.get(pl))
        .map_or(place_id, |pl| pl.name.as_str());
    let (text_vi, text_en) = if place_name == place_id {
        (text_vi, text_en)
    } else {
        sim_rules::text::ProseComposer::compose_ruin_formed(place_name, kind, year)
    };
    let event_id = log_shift_event_bilingual(db, year, "ruin_formed", &text_en, &text_vi);
    RuinFormResult {
        ok: true,
        ruin_id,
        stash_acct: stash_key,
        event_id,
    }
}

/// Resolves a ruin delve, routing every paid stone strictly from stash/pool via `MoneyLedger` (`minted == 0.0`).
pub fn resolve_ruin_delve(
    db: &mut WorldDb,
    ruin_id: &str,
    actor_id: PersonId,
    pool_market_key: Option<&str>,
    req_amt: f64,
    cfg: &DynamicAgesConfig,
) -> RuinDelveResult {
    let mut ledgers = ensure_ledgers(db);
    let mut ruins = ledgers
        .get("ruins")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let Some(idx) = ruins
        .iter()
        .position(|v| v.get("id").and_then(Value::as_str) == Some(ruin_id))
    else {
        return RuinDelveResult {
            ok: false,
            reason: "ruin_not_found".to_owned(),
            ..RuinDelveResult::default()
        };
    };
    let stash_key = ruins[idx]
        .get("stash_acct")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let target = if db.ledger.player_id() == Some(actor_id) {
        Holder::Player
    } else {
        Holder::Npc(actor_id)
    };
    let capped = req_amt.clamp(0.0, cfg.ruin_delve_cap.max(0.0));
    let mut from_stash = 0.0;
    if !stash_key.is_empty() && capped > 0.0 {
        let stash = Holder::Stash(MarketKey(stash_key));
        let take = capped.min(db.ledger.balance(&stash));
        if take > 0.0
            && let Ok(m) = db.ledger.transfer(
                &stash,
                &target,
                take,
                &MoneyCause::Moved("ruin_delve".to_owned()),
            )
        {
            from_stash = m;
        }
    }
    let mut from_pool = 0.0;
    let rem = (capped - from_stash).max(0.0);
    if rem > 0.0
        && let Some(mk_raw) = pool_market_key
    {
        let mk = MarketKey(mk_raw.to_owned());
        let floor = db.ledger.pool_reserve_floor(&mk);
        if let Ok(m) = db.ledger.transfer_above_floor(
            &Holder::Pool(mk),
            &target,
            rem.min(cfg.ruin_pool_salvage_cap),
            floor,
            &MoneyCause::Moved("ruin_delve_salvage".to_owned()),
        ) {
            from_pool = m;
        }
    }
    if let Some(obj) = ruins[idx].as_object_mut() {
        obj.insert(
            "delve_count".to_owned(),
            Value::Number((obj.get("delve_count").and_then(Value::as_u64).unwrap_or(0) + 1).into()),
        );
    }
    ledgers.insert("ruins".to_owned(), Value::Array(ruins));
    db.world.w_world_ledgers = Some(ledgers);
    RuinDelveResult {
        ok: true,
        reason: String::new(),
        ruin_id: ruin_id.to_owned(),
        from_stash,
        from_pool,
        total_paid: from_stash + from_pool,
        minted: 0.0,
    }
}

/// Formula F deterministic 5-year downsampling retaining `recent_annual` single-year rows
/// and capping total points at `max_points`, preserving `min()` on `commons_min_cover`.
pub fn downsample_annual_series(
    series: &mut Map<String, Value>,
    recent_annual: usize,
    max_points: usize,
) {
    while let Some(res_arr) = series.get("resolution_years").and_then(Value::as_array) {
        let mut annual_count = 0usize;
        let mut first_annual: Option<usize> = None;
        for (i, v) in res_arr.iter().enumerate() {
            if v.as_i64().unwrap_or(1) == 1 {
                if first_annual.is_none() {
                    first_annual = Some(i);
                }
                annual_count += 1;
            }
        }
        let Some(first) = first_annual else {
            break;
        };
        if annual_count < recent_annual + 5 || first + 4 >= res_arr.len() {
            break;
        }
        fold_series_slice(series, first, 5);
    }
    while series
        .get("years")
        .and_then(Value::as_array)
        .is_some_and(|a| a.len() > max_points)
    {
        if series
            .get("years")
            .and_then(Value::as_array)
            .map_or(0, Vec::len)
            < 2
        {
            break;
        }
        fold_series_slice(series, 0, 2);
    }
}

/// Returns a cloned `w_world_ledgers` map (or empty default).
#[must_use]
pub fn ensure_ledgers(db: &WorldDb) -> OrdMap<String, Value> {
    db.world.w_world_ledgers.clone().unwrap_or_default()
}

/// Logs a bilingual chronicle shift event with native EN and VI markup.
pub fn log_shift_event_bilingual(
    db: &mut WorldDb,
    year: i32,
    ev_type: &str,
    text_en: &str,
    text_vi: &str,
) -> Option<EventId> {
    let eid = EventId::from_u32(db.alloc_id("events"))?;
    let mut tp = OrdMap::new();
    tp.insert("en".to_owned(), Value::String(text_en.to_owned()));
    tp.insert("vi".to_owned(), Value::String(text_vi.to_owned()));
    db.upsert_event(
        eid,
        EventRecord {
            id: eid.to_string(),
            year: i64::from(year),
            season: 0,
            event_type: Some(ev_type.to_owned()),
            text: text_en.to_owned(),
            text_params: Some(tp),
            news: Some(true),
            ..EventRecord::default()
        },
    );
    Some(eid)
}

/// Appends one annual telemetry row into `series`.
pub fn push_series_row(series: &mut Map<String, Value>, year: i32, accum: &Map<String, Value>) {
    for (k, v) in [
        ("years", json!(year)),
        ("resolution_years", json!(1)),
        (
            "deaths_viol",
            json!(
                accum
                    .get("deaths_viol")
                    .and_then(Value::as_u64)
                    .unwrap_or(0)
            ),
        ),
        (
            "commons_min_cover",
            json!(
                accum
                    .get("commons_min_cover")
                    .and_then(Value::as_f64)
                    .unwrap_or(2.0)
            ),
        ),
    ] {
        if let Some(arr) = series.get_mut(k).and_then(Value::as_array_mut) {
            arr.push(v);
        } else {
            series.insert(k.to_owned(), Value::Array(vec![v]));
        }
    }
}

fn fold_series_slice(series: &mut Map<String, Value>, start: usize, count: usize) {
    if let Some(yrs) = series.get_mut("years").and_then(Value::as_array_mut)
        && start + count <= yrs.len()
    {
        let k = yrs[start + count - 1].clone();
        yrs.splice(start..start + count, [k]);
    }
    if let Some(res) = series
        .get_mut("resolution_years")
        .and_then(Value::as_array_mut)
        && start + count <= res.len()
    {
        let s: i64 = res[start..start + count]
            .iter()
            .map(|v| v.as_i64().unwrap_or(1))
            .sum();
        res.splice(start..start + count, [json!(s)]);
    }
    if let Some(dv) = series.get_mut("deaths_viol").and_then(Value::as_array_mut)
        && start + count <= dv.len()
    {
        let s: u64 = dv[start..start + count]
            .iter()
            .map(|v| v.as_u64().unwrap_or(0))
            .sum();
        dv.splice(start..start + count, [json!(s)]);
    }
    if let Some(cov) = series
        .get_mut("commons_min_cover")
        .and_then(Value::as_array_mut)
        && start + count <= cov.len()
    {
        let m = cov[start..start + count]
            .iter()
            .filter_map(Value::as_f64)
            .fold(f64::INFINITY, f64::min);
        cov.splice(
            start..start + count,
            [json!(if m.is_finite() { m } else { 2.0 })],
        );
    }
}
