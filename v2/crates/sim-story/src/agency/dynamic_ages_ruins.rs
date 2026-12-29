//! Permanent ruins, conserved delve salvage, and Formula F annual series downsampling.

use serde_json::{Map, Value, json};
use sim_core::{EventId, OrdMap, PersonId};
use sim_data::EventRecord;
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};

use super::{AnnualSeriesSnapshot, DynamicAgesConfig, RuinDelveResult, RuinFormResult};

const SERIES_FLOW_COLS: [&str; 6] = [
    "births",
    "deaths_nat",
    "deaths_viol",
    "high_bt_4s",
    "gdp_turnover",
    "auction_vol",
];

fn ruin_priority(kind: &str) -> u8 {
    match kind {
        "sect_fall" | "god_shatter" => 3,
        "ht_fall" => 2,
        _ => 1,
    }
}

/// Optional metadata for [`form_ruin_with_cfg`].
pub struct RuinFormSpec<'a> {
    pub place_id: &'a str,
    pub kind: &'a str,
    pub year: i32,
    pub season: u32,
    pub source_person: Option<PersonId>,
    pub divert_estate: f64,
}

/// Stamps a permanent ruin record honoring default caps and optionally diverting
/// `divert_estate` into a conserved stash account.
pub fn form_ruin(
    db: &mut WorldDb,
    place_id: &str,
    kind: &str,
    year: i32,
    season: u32,
    source_person: Option<PersonId>,
    divert_estate: f64,
) -> RuinFormResult {
    form_ruin_with_cfg(
        db,
        &RuinFormSpec {
            place_id,
            kind,
            year,
            season,
            source_person,
            divert_estate,
        },
        &DynamicAgesConfig::default(),
    )
}

/// Config-aware variant of [`form_ruin`] enforcing `ruin_per_place_cap`, `ruin_map_cap`, and
/// `ruin_ledger_cap` (`dynamic_ages.json`).
pub fn form_ruin_with_cfg(
    db: &mut WorldDb,
    spec: &RuinFormSpec<'_>,
    cfg: &DynamicAgesConfig,
) -> RuinFormResult {
    let place_id = spec.place_id;
    let kind = spec.kind;
    let year = spec.year;
    let season = spec.season;
    let source_person = spec.source_person;
    let divert_estate = spec.divert_estate;
    let mut ledgers = ensure_ledgers(db);
    let mut ruins = ledgers
        .get("ruins")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();

    // Per-place active ruin cap: merge/deepen when incoming priority <= lowest active (`RC04-P1-33`).
    let per_place_cap = cfg.ruin_per_place_cap.max(1);
    let active_here: Vec<usize> = ruins
        .iter()
        .enumerate()
        .filter(|(_, v)| {
            v.get("map_active").and_then(Value::as_bool).unwrap_or(true)
                && v.get("place_id").and_then(Value::as_str) == Some(place_id)
        })
        .map(|(i, _)| i)
        .collect();
    if active_here.len() >= per_place_cap
        && let Some(&lowest_idx) = active_here.iter().min_by_key(|&&i| {
            let rk = ruins[i]
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or("mega_battle");
            let ry = ruins[i].get("year").and_then(Value::as_i64).unwrap_or(0);
            (ruin_priority(rk), ry)
        })
    {
        let lowest_prio = ruin_priority(
            ruins[lowest_idx]
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or("mega_battle"),
        );
        if ruin_priority(kind) <= lowest_prio {
            let existing_id = ruins[lowest_idx]
                .get("id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            let existing_stash = ruins[lowest_idx]
                .get("stash_acct")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            let stash_clean = existing_stash
                .strip_prefix("stash:")
                .unwrap_or(&existing_stash)
                .to_owned();
            if divert_estate > 0.0
                && !stash_clean.is_empty()
                && let Some(pid) = source_person
            {
                let src_holder = if db.ledger.player_id() == Some(pid) {
                    Holder::Player
                } else {
                    Holder::Npc(pid)
                };
                let move_amt = divert_estate.min(db.ledger.balance(&src_holder).max(0.0));
                if move_amt > 0.0 {
                    let _ = db.ledger.transfer(
                        &src_holder,
                        &Holder::Stash(MarketKey(stash_clean)),
                        move_amt,
                        &MoneyCause::Moved("ruin_stash".to_owned()),
                    );
                }
            }
            if let Some(obj) = ruins[lowest_idx].as_object_mut() {
                let d = obj.get("depth").and_then(Value::as_u64).unwrap_or(1) + 1;
                let prev_bonus = obj
                    .get("salvage_bonus")
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0);
                let next_bonus = sim_core::gmath::snappedf((prev_bonus + 0.10).min(0.50), 0.01);
                obj.insert("depth".to_owned(), json!(d));
                obj.insert("salvage_bonus".to_owned(), json!(next_bonus));
                obj.insert("last_year".to_owned(), json!(year));
                obj.insert("salvage_eligible".to_owned(), Value::Bool(true));
            }
            ledgers.insert("ruins".to_owned(), Value::Array(ruins));
            db.world.w_world_ledgers = Some(ledgers);
            return RuinFormResult {
                ok: true,
                ruin_id: existing_id,
                stash_acct: existing_stash,
                event_id: None,
            };
        }
        if let Some(obj) = ruins[lowest_idx].as_object_mut() {
            obj.insert("map_active".to_owned(), Value::Bool(false));
        }
    }

    // Monotonic `ruin_seq` seeded from max existing numeric suffix (`RC6-04-P2-28`).
    let max_existing_seq = ruins.iter()
        .filter_map(|v| v.get("id").and_then(Value::as_str)?.rsplit('_').next()?.parse::<u64>().ok())
        .max().unwrap_or(0);
    let next_seq = ledgers.get("ruin_seq").and_then(Value::as_u64).unwrap_or(0)
        .max(max_existing_seq).max(ruins.len() as u64) + 1;
    ledgers.insert("ruin_seq".to_owned(), json!(next_seq));
    let ruin_id = format!("ruin_{year}_{kind}_{next_seq}");
    let stash_key = format!("ruin:{ruin_id}");
    let stash_acct = format!("stash:{stash_key}");
    if divert_estate > 0.0
        && let Some(pid) = source_person
    {
        let src_holder = if db.ledger.player_id() == Some(pid) { Holder::Player } else { Holder::Npc(pid) };
        let move_amt = divert_estate.min(db.ledger.balance(&src_holder).max(0.0));
        if move_amt > 0.0 {
            let _ = db.ledger.transfer(
                &src_holder,
                &Holder::Stash(MarketKey(stash_key.clone())),
                move_amt,
                &MoneyCause::Moved("ruin_stash".to_owned()),
            );
        }
    }
    // Sync `place.extras["status"] = "ruined"` (or `"scarred_landmark"` when active sect HQ or
    // last continental market, `RC6-04-P1-32`, oracle `dynamic_ages_engine.gd:1429-1497`).
    if let Some(pl_id) = crate::data_cache::parse_place_id_any(place_id) {
        let is_hq = db.sects.iter().any(|(_, s)| {
            s.status.as_deref().unwrap_or("active") == "active"
                && s.hq_place_id.as_deref() == Some(place_id)
        });
        let active_mk_cnt = db
            .markets
            .iter()
            .filter(|(k, m)| {
                k.starts_with("mk:")
                    && m.fields.get("detached").and_then(Value::as_bool) != Some(true)
            })
            .count();
        let is_last_mk = active_mk_cnt <= 1
            && db.places.get(pl_id).is_some_and(|p| {
                p.holder
                    .as_ref()
                    .and_then(Value::as_str)
                    .is_some_and(|h| db.markets.contains_key(&format!("mk:{h}")))
            });
        if let Some(pl) = db.places.get_mut(pl_id) {
            let status_tag = if is_hq || is_last_mk {
                "scarred_landmark"
            } else {
                "ruined"
            };
            pl.extras
                .insert("status".to_owned(), Value::String(status_tag.to_owned()));
        }
    }
    ruins.push(json!({
        "id": ruin_id,
        "place_id": place_id,
        "kind": kind,
        "year": year,
        "season": season,
        "stash_acct": stash_acct,
        "salvage_eligible": true,
        "salvage_bonus": 0.0,
        "delve_count": 0,
        "last_delve_season": -1,
        "map_active": true,
    }));

    // Enforce global active map cap (`ruin_map_cap`) and total ledger cap (`ruin_ledger_cap`).
    let map_cap = cfg.ruin_map_cap.max(1);
    while ruins.iter().filter(|v| v.get("map_active").and_then(Value::as_bool).unwrap_or(true)).count() > map_cap {
        let Some(evict_idx) = ruins.iter().enumerate()
            .filter(|(_, v)| v.get("map_active").and_then(Value::as_bool).unwrap_or(true))
            .min_by_key(|(_, v)| (
                ruin_priority(v.get("kind").and_then(Value::as_str).unwrap_or("mega_battle")),
                v.get("year").and_then(Value::as_i64).unwrap_or(0),
            ))
            .map(|(i, _)| i)
        else { break; };
        if let Some(obj) = ruins[evict_idx].as_object_mut() {
            obj.insert("map_active".to_owned(), Value::Bool(false));
        }
    }
    let ledger_cap = cfg.ruin_ledger_cap.max(map_cap);
    if ruins.len() > ledger_cap {
        let mut to_drop = ruins.len() - ledger_cap;
        let mut kept: Vec<Value> = Vec::with_capacity(ruins.len());
        for v in ruins {
            let active = v.get("map_active").and_then(Value::as_bool).unwrap_or(true);
            if !active && to_drop > 0 {
                let raw_st = v.get("stash_acct").and_then(Value::as_str).unwrap_or("");
                let pl_s = v.get("place_id").and_then(Value::as_str).unwrap_or("");
                let st_clean = raw_st.strip_prefix("stash:").unwrap_or(raw_st);
                let bal = if st_clean.is_empty() {
                    0.0
                } else {
                    db.ledger
                        .balance(&Holder::Stash(MarketKey(st_clean.to_owned())))
                        .max(0.0)
                };
                if bal > 0.0 {
                    // `RC16-4B-P2-16`: drop evicted ruin ONLY when `db.ledger.transfer` succeeds.
                    if let Some(mk) =
                        crate::quests::stage_items::resolve_active_market_fallback(db, Some(pl_s))
                    {
                        if db
                            .ledger
                            .transfer(
                                &Holder::Stash(MarketKey(st_clean.to_owned())),
                                &Holder::Pool(MarketKey(mk)),
                                bal,
                                &MoneyCause::Moved("ruin_ledger_sweep".to_owned()),
                            )
                            .is_ok()
                        {
                            to_drop -= 1;
                        } else {
                            kept.push(v);
                        }
                    } else {
                        kept.push(v);
                    }
                } else {
                    to_drop -= 1;
                }
            } else {
                kept.push(v);
            }
        }
        ruins = kept;
    }

    ledgers.insert("ruins".to_owned(), Value::Array(ruins));
    db.world.w_world_ledgers = Some(ledgers);

    let place_name = crate::data_cache::parse_place_id_any(place_id)
        .and_then(|pl| db.places.get(pl))
        .map_or(place_id, |pl| pl.name.as_str());
    let (text_vi, text_en) =
        sim_rules::text::ProseComposer::compose_ruin_formed(place_name, kind, year);
    let event_id = log_shift_event_bilingual(db, year, "ruin_formed", &text_en, &text_vi);
    RuinFormResult {
        ok: true,
        ruin_id,
        stash_acct,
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
    if !db.people.get(actor_id).is_some_and(|p| p.alive) {
        return RuinDelveResult {
            ok: false,
            reason: "actor_dead".to_owned(),
            ..RuinDelveResult::default()
        };
    }
    let cur_season = crate::story_facts::abs_season_of_db(db);
    let mut ledgers = ensure_ledgers(db);
    let mut ruins = ledgers
        .get("ruins")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let Some(idx) = ruins
        .iter()
        .position(|v| v.get("id").and_then(Value::as_str) == Some(ruin_id))
        .or_else(|| pick_delve_ruin_by_place(db, &ruins, ruin_id))
    else {
        return RuinDelveResult {
            ok: false,
            reason: "ruin_not_found".to_owned(),
            ..RuinDelveResult::default()
        };
    };
    let resolved_ruin_id = ruins[idx]
        .get("id")
        .and_then(Value::as_str)
        .unwrap_or(ruin_id)
        .to_owned();
    let eligible = ruins[idx]
        .get("salvage_eligible")
        .and_then(Value::as_bool)
        .unwrap_or(true);
    let raw_stash_key = ruins[idx]
        .get("stash_acct")
        .and_then(Value::as_str)
        .unwrap_or("");
    // v1 saves store `"stash:ruin:<id>"`; `MoneyLedger` keys omit `"stash:"` (`RC04-P1-33`).
    let stash_key = raw_stash_key
        .strip_prefix("stash:")
        .unwrap_or(raw_stash_key)
        .to_owned();
    let stash_avail = if stash_key.is_empty() {
        0.0
    } else {
        db.ledger
            .balance(&Holder::Stash(MarketKey(stash_key.clone())))
            .max(0.0)
    };
    // Oracle `dynamic_ages_engine.gd:1668-1678`: ALWAYS drain `stash_acct` first; `salvage_eligible`
    // gates only supplemental regional market-pool salvage (`RC4B-P1-07`).
    if !eligible && stash_avail <= 1e-9 {
        return RuinDelveResult {
            ok: false,
            reason: "ruin_exhausted".to_owned(),
            ruin_id: resolved_ruin_id,
            ..RuinDelveResult::default()
        };
    }
    let last_delve = ruins[idx]
        .get("last_delve_season")
        .and_then(Value::as_i64)
        .unwrap_or(-999_999);
    if last_delve >= cur_season {
        return RuinDelveResult {
            ok: false,
            reason: "ruin_delve_cooldown".to_owned(),
            ruin_id: resolved_ruin_id,
            ..RuinDelveResult::default()
        };
    }
    let target = if db.ledger.player_id() == Some(actor_id) {
        Holder::Player
    } else {
        Holder::Npc(actor_id)
    };
    let ruin_place_id = ruins[idx]
        .get("place_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let capped = req_amt.clamp(0.0, cfg.ruin_delve_cap.max(0.0));
    let mut from_stash = 0.0;
    if !stash_key.is_empty() && capped > 0.0 && stash_avail > 0.0 {
        let stash = Holder::Stash(MarketKey(stash_key));
        let take = capped.min(stash_avail);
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
    if eligible && rem > 0.0 {
        let resolved_mk = pool_market_key
            .map(|raw| raw.strip_prefix("mk:").unwrap_or(raw).to_owned())
            .filter(|k| {
                !k.is_empty()
                    && db.markets.get(&format!("mk:{k}")).is_none_or(|m| {
                        m.fields.get("detached").and_then(Value::as_bool) != Some(true)
                    })
            })
            .or_else(|| {
                crate::quests::stage_items::resolve_active_market_fallback(
                    db,
                    (!ruin_place_id.is_empty()).then_some(ruin_place_id.as_str()),
                )
            });
        if let Some(mk_clean) = resolved_mk {
            let salvage_bonus = ruins[idx]
                .get("salvage_bonus")
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
                .clamp(0.0, 0.50);
            let eff_salvage_cap = cfg.ruin_pool_salvage_cap.max(0.0) * (1.0 + salvage_bonus);
            let mk = MarketKey(mk_clean);
            let floor = db.ledger.pool_reserve_floor(&mk);
            if let Ok(m) = db.ledger.transfer_above_floor(
                &Holder::Pool(mk),
                &target,
                rem.min(eff_salvage_cap),
                floor,
                &MoneyCause::Moved("ruin_delve_salvage".to_owned()),
            ) {
                from_pool = m;
            }
        }
    }
    if let Some(obj) = ruins[idx].as_object_mut() {
        obj.insert(
            "delve_count".to_owned(),
            Value::Number((obj.get("delve_count").and_then(Value::as_u64).unwrap_or(0) + 1).into()),
        );
        obj.insert("last_delve_season".to_owned(), json!(cur_season));
    }
    ledgers.insert("ruins".to_owned(), Value::Array(ruins));
    db.world.w_world_ledgers = Some(ledgers);
    RuinDelveResult {
        ok: true,
        reason: String::new(),
        ruin_id: resolved_ruin_id,
        from_stash,
        from_pool,
        total_paid: from_stash + from_pool,
        minted: 0.0,
    }
}

/// Oracle 4-tier `place_id` delve lookup (`RC16-4B-P3-01`, `dynamic_ages_engine.gd:1609-1635`):
/// `(active+stashed > newest active > archived+stashed > newest archived)`, tie-breaking on
/// `(year desc, id desc)`.
fn pick_delve_ruin_by_place(db: &WorldDb, ruins: &[Value], place_id: &str) -> Option<usize> {
    let mut best: Option<(u8, i64, &str, usize)> = None;
    for (idx, v) in ruins.iter().enumerate() {
        if v.get("place_id").and_then(Value::as_str) != Some(place_id) {
            continue;
        }
        let is_act = v.get("map_active").and_then(Value::as_bool).unwrap_or(true);
        let raw_st = v.get("stash_acct").and_then(Value::as_str).unwrap_or("");
        let st_clean = raw_st.strip_prefix("stash:").unwrap_or(raw_st);
        let has_stash = !st_clean.is_empty()
            && db
                .ledger
                .balance(&Holder::Stash(MarketKey(st_clean.to_owned())))
                > 1e-6;
        let tier = match (is_act, has_stash) {
            (true, true) => 3_u8,
            (true, false) => 2_u8,
            (false, true) => 1_u8,
            (false, false) => 0_u8,
        };
        let yr = v.get("year").and_then(Value::as_i64).unwrap_or(0);
        let id = v.get("id").and_then(Value::as_str).unwrap_or("");
        let key = (tier, yr, id);
        if best.is_none_or(|b| key > (b.0, b.1, b.2)) {
            best = Some((tier, yr, id, idx));
        }
    }
    best.map(|b| b.3)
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
        // Only fold 5 consecutive single-year rows (`RC04-P2-18`).
        if !(first..first + 5).all(|i| res_arr[i].as_i64().unwrap_or(1) == 1) {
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

/// Appends one full 16-column annual telemetry row (plus `high_bt_4s`) into `series`.
pub(super) fn push_series_row(
    series: &mut Map<String, Value>,
    year: i32,
    accum: &Map<String, Value>,
    snap: &AnnualSeriesSnapshot,
) {
    let prev_len = series.get("years").and_then(Value::as_array).map_or(0, Vec::len);
    if prev_len > 0 {
        left_pad_all_columns(series, prev_len);
    }
    let u64_of = |k: &str| accum.get(k).and_then(Value::as_u64).unwrap_or(0);
    let f64_of = |k: &str, d: f64| accum.get(k).and_then(Value::as_f64).unwrap_or(d);
    let raw_cov = accum
        .get("commons_min_cover")
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v >= 0.0)
        .unwrap_or(snap.live_commons_min_cover);
    let cov = sim_core::gmath::snappedf(raw_cov.max(0.0), 0.001);
    for (k, v) in [
        ("years", json!(year)), ("living_pop", json!(snap.living_pop)),
        ("realm_counts", json!(snap.realm_counts)), ("births", json!(u64_of("births"))),
        ("deaths_nat", json!(u64_of("deaths_nat"))), ("deaths_viol", json!(u64_of("deaths_viol"))),
        ("high_bt_4s", json!(u64_of("high_bt_4s"))), ("money_supply", json!(snap.money_supply)),
        ("gdp_turnover", json!(f64_of("gdp_turnover", 0.0))),
        ("avg_price_idx", json!(snap.avg_price_idx)), ("commons_min_cover", json!(cov)),
        ("auction_vol", json!(f64_of("auction_vol", 0.0))),
        ("active_wars", json!(snap.active_wars)), ("active_arcs", json!(snap.active_arcs)),
        ("era_ids", json!(snap.era_id)), ("top_sects", Value::Array(snap.top_sects.clone())),
        ("resolution_years", json!(1)),
    ] {
        if let Some(arr) = series.get_mut(k).and_then(Value::as_array_mut) {
            arr.push(v);
        } else {
            series.insert(k.to_owned(), Value::Array(vec![v]));
        }
    }
}

fn left_pad_column(series: &mut Map<String, Value>, key: &str, target_len: usize, pad: &Value) {
    if let Some(arr) = series.get_mut(key).and_then(Value::as_array_mut) {
        if arr.len() < target_len {
            let mut padded = vec![pad.clone(); target_len - arr.len()];
            padded.append(arr);
            *arr = padded;
        }
    } else {
        series.insert(key.to_owned(), Value::Array(vec![pad.clone(); target_len]));
    }
}

fn left_pad_all_columns(series: &mut Map<String, Value>, target_len: usize) {
    for (col, pad) in [
        ("resolution_years", json!(1)), ("living_pop", json!(0)),
        ("realm_counts", json!([0, 0, 0, 0, 0])), ("births", json!(0)),
        ("deaths_nat", json!(0)), ("deaths_viol", json!(0)), ("high_bt_4s", json!(0)),
        ("money_supply", json!(0)), ("gdp_turnover", json!(0.0)), ("avg_price_idx", json!(1.0)),
        ("commons_min_cover", json!(2.0)), ("auction_vol", json!(0.0)), ("active_wars", json!(0)),
        ("active_arcs", json!(0)), ("era_ids", json!("great_compact")), ("top_sects", json!([])),
    ] {
        left_pad_column(series, col, target_len, &pad);
    }
}

fn fold_series_slice(series: &mut Map<String, Value>, start: usize, count: usize) {
    let years_len = series.get("years").and_then(Value::as_array).map_or(0, Vec::len);
    if years_len == 0 || count == 0 || start + count > years_len {
        return;
    }
    left_pad_all_columns(series, years_len);
    if let Some(arr) = series.get_mut("years").and_then(Value::as_array_mut)
        && start + count <= arr.len()
    {
        let mid = arr[start + count / 2].clone();
        arr.splice(start..start + count, [mid]);
    }
    for col in [
        "living_pop", "realm_counts", "money_supply", "avg_price_idx",
        "active_wars", "active_arcs", "era_ids", "top_sects",
    ] {
        if let Some(arr) = series.get_mut(col).and_then(Value::as_array_mut)
            && start + count <= arr.len()
        {
            let k = arr[start + count - 1].clone();
            arr.splice(start..start + count, [k]);
        }
    }
    if let Some(res) = series.get_mut("resolution_years").and_then(Value::as_array_mut)
        && start + count <= res.len()
    {
        let s: i64 = res[start..start + count].iter().map(|v| v.as_i64().unwrap_or(1)).sum();
        res.splice(start..start + count, [json!(s)]);
    }
    for col in SERIES_FLOW_COLS {
        if let Some(arr) = series.get_mut(col).and_then(Value::as_array_mut)
            && start + count <= arr.len()
        {
            let sum: f64 = arr[start..start + count]
                .iter()
                .map(|v| v.as_f64().or_else(|| v.as_i64().map(|n| n as f64)).unwrap_or(0.0))
                .sum();
            arr.splice(start..start + count, [json!((sum / count as f64).round() as i64)]);
        }
    }
    if let Some(cov) = series.get_mut("commons_min_cover").and_then(Value::as_array_mut)
        && start + count <= cov.len()
    {
        let m = cov[start..start + count].iter().filter_map(Value::as_f64).fold(f64::INFINITY, f64::min);
        cov.splice(start..start + count, [json!(if m.is_finite() { m } else { 2.0 })]);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn full_16_column_series_formula_f_averages_flows_and_left_pads() {
        let mut series = Map::new();
        for i in 0..210_i32 {
            let off = (i % 5) as u64;
            let acc: Map<String, Value> = [
                ("births", json!(10 + off)), ("deaths_nat", json!(4 + off)),
                ("deaths_viol", json!(1 + off)), ("high_bt_4s", json!(2 + off)),
                ("gdp_turnover", json!(100.0 + (off as f64) * 10.0)),
                ("auction_vol", json!(50.0 + (off as f64) * 5.0)),
                ("commons_min_cover", json!(if i == 2 { 0.75 } else { 2.5 })),
            ].into_iter().map(|(k, v)| (k.to_owned(), v)).collect();
            let snap = AnnualSeriesSnapshot {
                living_pop: 500 + i as u64, realm_counts: [400, 70, 20, 8, 2 + (i as u64 % 3)],
                money_supply: 100_000 + i64::from(i) * 10, avg_price_idx: 1.0 + f64::from(i % 5) * 0.01,
                live_commons_min_cover: 2.0, active_wars: (i % 4) as u64, active_arcs: (i % 7) as u64,
                era_id: if i < 5 { "great_compact" } else { "golden_trade" }.to_owned(),
                top_sects: vec![json!(["s1", 50_000, 42, 1200 + i, 3])],
            };
            push_series_row(&mut series, 1200 + i, &acc, &snap);
        }
        downsample_annual_series(&mut series, 200, 250);
        let expected_len = series["years"].as_array().map_or(0, Vec::len);
        assert_eq!(expected_len, 202);
        for k in [
            "years", "living_pop", "realm_counts", "births", "deaths_nat", "deaths_viol",
            "high_bt_4s", "money_supply", "gdp_turnover", "avg_price_idx", "commons_min_cover",
            "auction_vol", "active_wars", "active_arcs", "era_ids", "top_sects", "resolution_years",
        ] {
            assert_eq!(series[k].as_array().map_or(0, Vec::len), expected_len, "col {k}");
        }
        // B#5: midpoint year + averaged flows (mean of 10..=14 is 12, gdp 100..=140 is 120, auc 50..=70 is 60).
        assert_eq!(series["years"][0], json!(1202));
        assert_eq!(series["resolution_years"][0], json!(5));
        assert_eq!(series["births"][0], json!(12));
        assert_eq!(series["gdp_turnover"][0], json!(120));
        assert_eq!(series["auction_vol"][0], json!(60));
        assert_eq!(series["high_bt_4s"][0], json!(4));
        assert!((series["commons_min_cover"][0].as_f64().unwrap_or(0.0) - 0.75).abs() < 1e-9);
        assert_eq!(series["living_pop"][0], json!(504));
        assert_eq!(series["era_ids"][0], json!("great_compact"));
        // B#7: legacy series missing columns or shorter than `years` is left-padded before push.
        let mut legacy = Map::new();
        legacy.insert("years".to_owned(), json!([1200, 1201, 1202]));
        legacy.insert("births".to_owned(), json!([7]));
        let mut db = WorldDb::new();
        let p1 = PersonId::from_u32(1).expect("p1");
        db.ledger.set_player_id_raw(Some(p1));
        let _ = db.ledger.mint(&Holder::Player, 5_000.0, &MoneyCause::Custom("t".to_owned()));
        let _ = db.ledger.mint(&Holder::Pool(MarketKey("s1".to_owned())), 1_200.0, &MoneyCause::Custom("t".to_owned()));
        // B#4: annual_series money_supply excludes Holder::Player (1200, not 6200).
        let init = super::super::build_initial_annual_series(&db, 1203, "golden_trade");
        assert_eq!(init["money_supply"][0], json!(1200));
        let snap = super::super::collect_annual_series_snapshot(&db, 1203, "golden_trade", None);
        push_series_row(&mut legacy, 1203, &Map::new(), &snap);
        assert_eq!(legacy["births"], json!([0, 0, 7, 0]));
        assert_eq!(legacy["era_ids"], json!(["great_compact", "great_compact", "great_compact", "golden_trade"]));
        assert_eq!(legacy["money_supply"], json!([0, 0, 0, 1200]));
    }
}
