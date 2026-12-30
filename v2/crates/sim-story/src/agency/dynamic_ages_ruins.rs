//! Permanent ruins, conserved delve salvage, and Formula F annual series downsampling.

use serde_json::{Value, json};
use sim_core::{EventId, OrdMap, PersonId};
use sim_data::EventRecord;
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};

pub use super::super::dynamic_ages_series::downsample_annual_series;
pub(super) use super::super::dynamic_ages_series::push_series_row;
use super::{DynamicAgesConfig, RuinDelveResult, RuinFormResult};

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
    let max_existing_seq = ruins
        .iter()
        .filter_map(|v| {
            v.get("id")
                .and_then(Value::as_str)?
                .rsplit('_')
                .next()?
                .parse::<u64>()
                .ok()
        })
        .max()
        .unwrap_or(0);
    let next_seq = ledgers
        .get("ruin_seq")
        .and_then(Value::as_u64)
        .unwrap_or(0)
        .max(max_existing_seq)
        .max(ruins.len() as u64)
        + 1;
    ledgers.insert("ruin_seq".to_owned(), json!(next_seq));
    let ruin_id = format!("ruin_{year}_{kind}_{next_seq}");
    let stash_key = format!("ruin:{ruin_id}");
    let stash_acct = format!("stash:{stash_key}");
    if divert_estate > 0.0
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
    while ruins
        .iter()
        .filter(|v| v.get("map_active").and_then(Value::as_bool).unwrap_or(true))
        .count()
        > map_cap
    {
        let Some(evict_idx) = ruins
            .iter()
            .enumerate()
            .filter(|(_, v)| v.get("map_active").and_then(Value::as_bool).unwrap_or(true))
            .min_by_key(|(_, v)| {
                (
                    ruin_priority(
                        v.get("kind")
                            .and_then(Value::as_str)
                            .unwrap_or("mega_battle"),
                    ),
                    v.get("year").and_then(Value::as_i64).unwrap_or(0),
                )
            })
            .map(|(i, _)| i)
        else {
            break;
        };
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
    let total_paid = from_stash + from_pool;
    // T-073: Feed funded NPC ruin delves into visible S2 `breakthrough_catalyst` modifier.
    if total_paid > 0.0 {
        let bonus = (0.08 + total_paid / 600.0).clamp(0.08, 0.18);
        let _ = sim_world::demographics::grant_breakthrough_catalyst(
            db,
            actor_id,
            bonus,
            12.0,
            12,
            "ruin_delve",
        );
    }
    RuinDelveResult {
        ok: true,
        reason: String::new(),
        ruin_id: resolved_ruin_id,
        from_stash,
        from_pool,
        total_paid,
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
