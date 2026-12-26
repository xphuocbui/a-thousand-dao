//! Pure metric aggregation, honest EN/VI prose QA, and deep-sparse JSON UTF-8 byte measurement.

use std::collections::{BTreeMap, BTreeSet};
use std::io::Write;

use serde_json::Value;
use sim_core::PersonId;
use sim_state::{Holder, SessionState, WorldDb};

struct ByteCountWriter(usize);

impl Write for ByteCountWriter {
    fn write(&mut self, buf: &[u8]) -> std::io::Result<usize> {
        self.0 = self.0.saturating_add(buf.len());
        Ok(buf.len())
    }

    fn flush(&mut self) -> std::io::Result<()> {
        Ok(())
    }
}

/// Computes minimum `pool_bal / last_comm_paid` across markets that paid commission.
/// Returns `None` if no market paid commission yet; returns `Some(0.0)` when ANY paying pool is bankrupt!
pub(crate) fn min_pool_cover_seasons(db: &WorldDb) -> Option<f64> {
    let mut min_cover: Option<f64> = None;
    for (key, mkt) in db.markets.iter() {
        let msid = mkt
            .fields
            .get("sect_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| key.strip_prefix("mk:"));
        let Some(msid) = msid else {
            continue;
        };
        let comm = mkt
            .fields
            .get("last_comm_paid")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        if comm > 0.0 {
            let bal = db
                .ledger
                .balance(&Holder::Pool(sim_state::MarketKey(msid.to_owned())));
            let cov = (bal / comm).max(0.0);
            min_cover = Some(min_cover.map_or(cov, |prev| prev.min(cov)));
        }
    }
    min_cover
}

pub(crate) fn count_great_sects(db: &WorldDb) -> usize {
    db.sects
        .iter()
        .filter(|(_, s)| {
            s.status.as_deref() != Some("fallen") && s.kind.as_deref() == Some("great")
        })
        .count()
}

pub(crate) fn great_sect_set(db: &WorldDb) -> BTreeSet<u32> {
    db.sects
        .iter()
        .filter(|(_, s)| {
            s.status.as_deref() != Some("fallen") && s.kind.as_deref() == Some("great")
        })
        .map(|(sid, _)| sid.as_u32())
        .collect()
}

pub(crate) fn living_realm_ids(db: &WorldDb, realm: i64) -> BTreeSet<u32> {
    db.living()
        .iter()
        .copied()
        .filter(|&pid| {
            db.people
                .get(pid)
                .is_some_and(|p| !p.is_beast && p.realm_index == realm)
        })
        .map(PersonId::as_u32)
        .collect()
}

pub(crate) fn living_realm_counts(db: &WorldDb) -> [usize; 5] {
    let mut counts = [0usize; 5];
    for &pid in db.living() {
        if let Some(p) = db.people.get(pid)
            && !p.is_beast
        {
            counts[p.realm_index.clamp(0, 4) as usize] += 1;
        }
    }
    counts
}

pub(crate) fn read_active_era(db: &WorldDb) -> String {
    db.world
        .w_world_ledgers
        .as_ref()
        .and_then(|m| m.get("active_era_id"))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned()
}

pub(crate) fn count_permanent_ruins(db: &WorldDb) -> usize {
    db.world
        .w_world_ledgers
        .as_ref()
        .and_then(|m| m.get("ruins"))
        .and_then(Value::as_array)
        .map_or(0, Vec::len)
}

/// Returns `(compressed_bytes, series_points)` for `w_world_ledgers["annual_series"]`.
/// Note: `sim-session` uses `lz4_flex` because `flate2` is not in the crate manifest.
pub(crate) fn measure_annual_series_bytes(db: &WorldDb) -> (usize, usize) {
    let Some(series) = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|m| m.get("annual_series"))
    else {
        return (0, 0);
    };
    let points = series
        .get("years")
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    let raw = match serde_json::to_vec(series) {
        Ok(bytes) => bytes,
        Err(_) => return (0, points),
    };
    (lz4_flex::compress_prepend_size(&raw).len(), points)
}

fn median(vals: &mut [usize]) -> f64 {
    if vals.is_empty() {
        return 0.0;
    }
    vals.sort();
    vals[vals.len() / 2] as f64
}

/// Returns `(memories_p50, memories_mean, kinds_p50, kinds_mean)` across living cast.
pub(crate) fn compute_cast_memory_stats(
    db: &WorldDb,
    cast_ids: &[PersonId],
) -> (f64, f64, f64, f64) {
    if cast_ids.is_empty() {
        return (0.0, 0.0, 0.0, 0.0);
    }
    let mut mems = Vec::new();
    let mut kinds_v = Vec::new();
    for &pid in cast_ids {
        if let Some(p) = db.people.get(pid)
            && p.alive
        {
            mems.push(p.memories.len());
            let mut kinds = BTreeSet::new();
            for m in &p.memories {
                if let Some(k) = m.get("kind").and_then(Value::as_str) {
                    kinds.insert(k);
                }
            }
            kinds_v.push(kinds.len());
        }
    }
    if mems.is_empty() {
        return (0.0, 0.0, 0.0, 0.0);
    }
    let n = mems.len() as f64;
    let mem_mean = mems.iter().sum::<usize>() as f64 / n;
    let kind_mean = kinds_v.iter().sum::<usize>() as f64 / n;
    (median(&mut mems), mem_mean, median(&mut kinds_v), kind_mean)
}

/// Computes `(p50_yr, p95_yr)` inter-memory beat spacing for living cast members
/// within the rolling 60-year active memory window (matching v1 `phase4_gate2_soak.gd`).
pub(crate) fn compute_cast_pacing_stats(
    db: &WorldDb,
    cast_ids: &[PersonId],
    end_year: i32,
) -> (f64, f64) {
    let min_yr = (end_year - 60) as f64;
    let mut gaps_yr = Vec::new();
    for &pid in cast_ids {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive {
            continue;
        }
        let apply_window = p.memories.len() >= 16;
        let mut yrs: Vec<f64> = p
            .memories
            .iter()
            .filter_map(|m| {
                let yr = m.get("yr").and_then(Value::as_f64)?;
                if apply_window && yr < min_yr {
                    return None;
                }
                let s = m.get("s").and_then(Value::as_f64).unwrap_or(0.0);
                Some(yr + s * 0.25)
            })
            .collect();
        yrs.sort_by(f64::total_cmp);
        for w in yrs.windows(2) {
            let d = (w[1] - w[0]).max(0.0);
            if d > 0.0 {
                gaps_yr.push(d);
            }
        }
    }
    if gaps_yr.is_empty() {
        return (0.0, 0.0);
    }
    gaps_yr.sort_by(f64::total_cmp);
    let p50 = gaps_yr[gaps_yr.len() / 2];
    let p95_idx = ((gaps_yr.len() as f64 * 0.95).ceil() as usize)
        .saturating_sub(1)
        .min(gaps_yr.len() - 1);
    (p50, gaps_yr[p95_idx])
}

fn is_raw_machine_key(s: &str) -> bool {
    let Some((prefix, _)) = s.trim().split_once(':') else {
        return false;
    };
    !prefix.is_empty()
        && prefix.contains('_')
        && prefix
            .bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'_')
}

fn has_vi_diacritic(s: &str) -> bool {
    s.chars().any(|c| {
        matches!(
            c,
            'ă' | 'â'
                | 'đ'
                | 'ê'
                | 'ô'
                | 'ơ'
                | 'ư'
                | 'Ă'
                | 'Â'
                | 'Đ'
                | 'Ê'
                | 'Ô'
                | 'Ơ'
                | 'Ư'
                | 'à'
                | 'á'
                | 'ả'
                | 'ã'
                | 'ạ'
                | 'è'
                | 'é'
                | 'ẻ'
                | 'ẽ'
                | 'ẹ'
                | 'ì'
                | 'í'
                | 'ỉ'
                | 'ĩ'
                | 'ị'
                | 'ò'
                | 'ó'
                | 'ỏ'
                | 'õ'
                | 'ọ'
                | 'ù'
                | 'ú'
                | 'ủ'
                | 'ũ'
                | 'ụ'
                | 'ỳ'
                | 'ý'
                | 'ỷ'
                | 'ỹ'
                | 'ỵ'
        )
    })
}

fn has_whole_word_ci(s: &str, word: &str) -> bool {
    s.split(|c: char| !c.is_ascii_alphanumeric() && c != '_')
        .any(|tok| tok.eq_ignore_ascii_case(word))
}

fn line_clean(s: &str) -> bool {
    !s.is_empty()
        && !s.contains("NaN")
        && !has_whole_word_ci(s, "undefined")
        && !s.contains("TODO")
        && !s.contains("%s")
        && !s.contains("{{")
        && !s.contains("  ")
        && !has_whole_word_ci(s, "null")
        && !is_raw_machine_key(s)
        && s.chars().filter(|&c| c == '[').count() == s.chars().filter(|&c| c == ']').count()
}

/// Checks English runtime headline hygiene (rejects placeholders, broken brackets, and raw machine keys).
pub(crate) fn check_prose_hygiene_en(headlines: &[String]) -> bool {
    !headlines.is_empty() && headlines.iter().all(|s| line_clean(s))
}

/// Honest Vietnamese runtime prose QA: zero fabricated English+suffix text!
/// Requires EVERY generated runtime headline to have clean genuine Vietnamese text with diacritics.
pub(crate) fn check_prose_hygiene_vi(
    headlines_vi: &[String],
    headlines_en: &[String],
    missing_vi_count: usize,
) -> bool {
    if missing_vi_count > 0 || headlines_vi.is_empty() || headlines_vi == headlines_en {
        return false;
    }
    headlines_vi
        .iter()
        .all(|s| line_clean(s) && has_vi_diacritic(s))
}

pub(crate) struct HeadlineBufs {
    pub(crate) en: Vec<String>,
    pub(crate) vi: Vec<String>,
    pub(crate) missing_vi_count: usize,
    pub(crate) macro_count: usize,
    /// `(year, importance_tier, seq, event_type, war_pair_key)` matching v1 `world_headlines(sort="importance")`.
    pub(crate) top50_entries: Vec<(i64, u8, usize, String, String)>,
}

impl HeadlineBufs {
    pub(crate) fn new() -> Self {
        Self {
            en: Vec::new(),
            vi: Vec::new(),
            missing_vi_count: 0,
            macro_count: 0,
            top50_entries: Vec::new(),
        }
    }

    /// Computes `(war_ended_in_top50, war_decl_repeat_max)` over the exact v1
    /// `phase4_gate2_soak.gd:_audit_world_headlines_y1350_1400(limit=50, sort="importance")` window.
    pub(crate) fn top50_war_stats(
        &self,
        end_year: i32,
        seasons_run: u32,
        spy: u32,
    ) -> (bool, usize) {
        let win_seasons = spy.saturating_mul(50).max(1);
        let min_year = if seasons_run >= win_seasons {
            i64::from(end_year - 50)
        } else {
            i64::MIN
        };
        let mut window: Vec<&(i64, u8, usize, String, String)> = self
            .top50_entries
            .iter()
            .filter(|(yr, _, _, _, _)| *yr >= min_year)
            .collect();
        window.sort_by(|a, b| {
            b.1.cmp(&a.1)
                .then_with(|| b.0.cmp(&a.0))
                .then_with(|| b.2.cmp(&a.2))
        });
        let war_ended_total_in_window = window
            .iter()
            .filter(|(_, _, _, kind, _)| kind == "war_ended")
            .count();
        let mut has_war_ended = false;
        let mut decl_counts: BTreeMap<&str, usize> = BTreeMap::new();
        for (_, _, _, kind, pair_key) in window.into_iter().take(50) {
            if kind == "war_ended" {
                has_war_ended = true;
            } else if kind == "war_declared" && !pair_key.is_empty() {
                *decl_counts.entry(pair_key.as_str()).or_insert(0) += 1;
            }
        }
        let max_rep = decl_counts.values().copied().max().unwrap_or(0);
        // Oracle `phase4_gate2_soak.gd:8425`: `y1350_war_ended_count == 0 || top50_war_ended >= 1`.
        let war_ok = war_ended_total_in_window == 0 || has_war_ended;
        (war_ok, max_rep)
    }
}

/// Collects ONLY runtime non-authored news events with real `text_vi` (never synthesizes fake VI!).
/// Does NOT double-count era/great-power auto-pauses already tracked by the soak loop.
pub(crate) fn collect_vi_en_events(
    db: &WorldDb,
    from_id: u32,
    to_id: u32,
    bufs: &mut HeadlineBufs,
) -> usize {
    let mut war_pauses = 0usize;
    for raw_eid in from_id..to_id {
        let Some(eid) = sim_core::EventId::from_u32(raw_eid) else {
            continue;
        };
        let Some(ev) = db.events.get(eid) else {
            continue;
        };
        if ev.news != Some(true) {
            continue;
        }
        // Exclude authored Y0-Y1200 history rows from runtime prose checks.
        if ev
            .data
            .as_ref()
            .and_then(|d| d.get("authored"))
            .and_then(Value::as_bool)
            == Some(true)
        {
            continue;
        }
        let line_en = ev.text.trim();
        if line_en.is_empty() {
            continue;
        }
        let et = ev.event_type.as_deref().unwrap_or("");
        let real_vi = ev
            .data
            .as_ref()
            .and_then(|d| d.get("text_vi"))
            .and_then(Value::as_str)
            .filter(|s| !s.trim().is_empty())
            .or_else(|| {
                ev.text_params
                    .as_ref()
                    .and_then(|tp| tp.get("vi"))
                    .and_then(Value::as_str)
                    .filter(|s| !s.trim().is_empty())
            })
            .map(str::to_owned);
        let tracked = matches!(
            et,
            "war_declared"
                | "war_ended"
                | "dynamic_era_shift"
                | "great_power_shift"
                | "sect_fallen"
                | "ruin_formed"
                | "milestone_outcome"
                | "arc_climax"
                | "realm_opened"
                | "realm_closed"
        );
        // RC15-5B-23: audit EVERY `news == true` headline (oracle `_audit_world_headlines`);
        // only tracked kinds carry authored VI text, so VI accounting stays scoped to them.
        bufs.en.push(line_en.to_owned());
        let imp: u8 = match et {
            "dynamic_era_shift" | "sect_fallen" | "ruin_formed" => 4,
            "war_ended" | "war_declared" | "great_power_shift" => 3,
            "arc_climax" | "realm_opened" | "realm_closed" => 2,
            _ => 1,
        };
        let seq = bufs.top50_entries.len();
        let war_pair_key = if et == "war_declared" {
            let mut ids: Vec<&str> = ev.people.iter().filter_map(Value::as_str).collect();
            ids.sort();
            if ids.is_empty() {
                line_en.to_owned()
            } else {
                ids.join(":")
            }
        } else {
            String::new()
        };
        bufs.top50_entries
            .push((ev.year, imp, seq, et.to_owned(), war_pair_key));
        if tracked {
            match real_vi {
                Some(v) => bufs.vi.push(v),
                None => bufs.missing_vi_count += 1,
            }
        }
        match et {
            "war_declared" => {
                bufs.macro_count += 1;
                war_pauses += 1;
            }
            "war_ended" | "sect_fallen" | "ruin_formed" => {
                bufs.macro_count += 1;
                war_pauses += 1;
            }
            "dynamic_era_shift" | "great_power_shift" => {
                bufs.macro_count += 1;
            }
            _ => {}
        }
    }
    war_pauses
}

pub(crate) fn count_relationship_violations(db: &WorldDb) -> usize {
    let mut violations = 0usize;
    let mut pair_flags: BTreeMap<(u32, u32), u8> = BTreeMap::new();
    let mut living_dao_lu_count: BTreeMap<u32, usize> = BTreeMap::new();
    for (_, t) in db.ties.iter() {
        let (Some(a), Some(b)) = (
            sim_state::parse_prefixed_id::<PersonId>("p", &t.a),
            sim_state::parse_prefixed_id::<PersonId>("p", &t.b),
        ) else {
            violations += 1;
            continue;
        };
        if a == b {
            violations += 1;
            continue;
        }
        let (Some(pa), Some(pb)) = (db.people.get(a), db.people.get(b)) else {
            violations += 1;
            continue;
        };
        let key = if a.as_u32() <= b.as_u32() {
            (a.as_u32(), b.as_u32())
        } else {
            (b.as_u32(), a.as_u32())
        };
        let Some(pin_obj) = t.pin.as_ref().and_then(Value::as_object) else {
            continue;
        };
        let mut mask = 0_u8;
        if pin_obj.contains_key("dao_lu") {
            mask |= 1;
            if pa.alive && pb.alive {
                *living_dao_lu_count.entry(a.as_u32()).or_insert(0) += 1;
                *living_dao_lu_count.entry(b.as_u32()).or_insert(0) += 1;
            }
        }
        if pin_obj.contains_key("su_do") {
            mask |= 2;
        }
        if pin_obj.contains_key("ket_nghia") {
            mask |= 4;
        }
        if pin_obj.contains_key("kin") {
            mask |= 8;
        }
        if mask != 0 {
            *pair_flags.entry(key).or_insert(0) |= mask;
        }
    }
    violations
        + pair_flags
            .values()
            .filter(|&&m| {
                ((m & 1) != 0 && (m & (2 | 4 | 8)) != 0) || ((m & 2) != 0 && (m & 4) != 0)
            })
            .count()
        + living_dao_lu_count.values().filter(|&&cnt| cnt > 1).count()
}

fn strip_nulls_deep(v: &mut Value) {
    match v {
        Value::Object(map) => {
            map.retain(|_, val| !val.is_null());
            for val in map.values_mut() {
                strip_nulls_deep(val);
            }
        }
        Value::Array(arr) => {
            for val in arr.iter_mut() {
                strip_nulls_deep(val);
            }
        }
        _ => {}
    }
}

fn write_sparse_json<T: serde::Serialize>(w: &mut ByteCountWriter, val: &T) {
    if let Ok(mut v) = serde_json::to_value(val) {
        strip_nulls_deep(&mut v);
        let _ = serde_json::to_writer(w, &v);
    }
}

/// Measures the REAL deep-sparse serialized UTF-8 JSON size across all `WorldDb` tables + `session`
/// including outer table keys and structural JSON delimiters (`RC5B-P2-05`).
pub(crate) fn measure_save_utf8_bytes(db: &WorldDb, session: &SessionState) -> usize {
    let mut w = ByteCountWriter(2); // outer `{}`
    let mut write_table = |key: &str, count: usize, f: &mut dyn FnMut(&mut ByteCountWriter)| {
        // `"<key>":[...],` wrapper overhead + per-record comma separators.
        w.0 += key.len() + 6 + count.saturating_sub(1);
        f(&mut w);
    };
    write_table("people", db.people.len(), &mut |bw| {
        for (_, p) in db.people.iter() {
            write_sparse_json(bw, p);
        }
    });
    write_table("items", db.items.len(), &mut |bw| {
        for (_, it) in db.items.iter() {
            write_sparse_json(bw, it);
        }
    });
    write_table("places", db.places.len(), &mut |bw| {
        for (_, pl) in db.places.iter() {
            write_sparse_json(bw, pl);
        }
    });
    write_table("provinces", db.provinces.len(), &mut |bw| {
        for (_, pr) in db.provinces.iter() {
            write_sparse_json(bw, pr);
        }
    });
    write_table("sects", db.sects.len(), &mut |bw| {
        for (_, s) in db.sects.iter() {
            write_sparse_json(bw, s);
        }
    });
    write_table("regions", db.regions.len(), &mut |bw| {
        for (_, r) in db.regions.iter() {
            write_sparse_json(bw, r);
        }
    });
    write_table("ties", db.ties.len(), &mut |bw| {
        for (_, t) in db.ties.iter() {
            write_sparse_json(bw, t);
        }
    });
    write_table("events", db.events.len(), &mut |bw| {
        for (_, ev) in db.events.iter() {
            write_sparse_json(bw, ev);
        }
    });
    write_table("ratings", db.ratings.len(), &mut |bw| {
        for (_, rt) in db.ratings.iter() {
            write_sparse_json(bw, rt);
        }
    });
    write_table("markets", db.markets.len(), &mut |bw| {
        for (_, mk) in db.markets.iter() {
            write_sparse_json(bw, mk);
        }
    });
    write_table("great_projects", db.great_projects.len(), &mut |bw| {
        for (_, gp) in db.great_projects.iter() {
            write_sparse_json(bw, gp);
        }
    });
    write_table("auctions", db.auctions.len(), &mut |bw| {
        for (_, auc) in db.auctions.iter() {
            write_sparse_json(bw, auc);
        }
    });
    write_table("standing", db.standing.len(), &mut |bw| {
        for (_, st) in db.standing.iter() {
            write_sparse_json(bw, st);
        }
    });
    for (k, val_fn) in [
        (
            "world",
            (&|bw: &mut ByteCountWriter| write_sparse_json(bw, &db.world))
                as &dyn Fn(&mut ByteCountWriter),
        ),
        ("ledger", &|bw| write_sparse_json(bw, &db.ledger)),
        ("event_store", &|bw| write_sparse_json(bw, &db.event_store)),
        ("quests", &|bw| write_sparse_json(bw, &db.quests)),
        ("quest_boards", &|bw| {
            write_sparse_json(bw, &db.quest_boards)
        }),
        ("quest_meta", &|bw| write_sparse_json(bw, &db.quest_meta)),
        ("next_ids", &|bw| write_sparse_json(bw, &db.next_ids)),
        ("session", &|bw| write_sparse_json(bw, session)),
    ] {
        w.0 += k.len() + 4;
        val_fn(&mut w);
    }
    w.0
}
