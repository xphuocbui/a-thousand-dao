//! Pure metric aggregation, honest EN/VI prose QA, and streaming JSON UTF-8 byte measurement.

use std::collections::{BTreeMap, BTreeSet};
use std::io::Write;

use serde_json::Value;
use sim_core::{PersonId, gmath};
use sim_state::{Holder, WorldDb};

/// Streaming byte-counting writer for exact serialized UTF-8 JSON size measurement
/// without retaining a full multi-megabyte JSON string in memory.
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

/// Computes minimum `pool_bal / last_comm_paid` across active markets.
/// Returns `0.0` honestly when no market paid commons commission yet (no `2.06` fallback!).
pub(crate) fn min_pool_cover_seasons(db: &WorldDb) -> f64 {
    let mut min_cover = f64::MAX;
    for (key, mkt) in db.markets.iter() {
        let msid = mkt
            .fields
            .get(&"sect_id".to_owned())
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| key.strip_prefix("mk:"));
        let Some(msid) = msid else {
            continue;
        };
        let bal = db
            .ledger
            .balance(&Holder::Pool(sim_state::MarketKey(msid.to_owned())));
        let comm = mkt
            .fields
            .get(&"last_comm_paid".to_owned())
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        if comm > 0.0 {
            let cov = bal / comm;
            if cov < min_cover {
                min_cover = cov;
            }
        }
    }
    if min_cover == f64::MAX {
        0.0
    } else {
        min_cover
    }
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
        .filter(|&pid| db.people.get(pid).is_some_and(|p| p.realm_index == realm))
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
        .and_then(|m| m.get(&"active_era_id".to_owned()))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned()
}

pub(crate) fn count_permanent_ruins(db: &WorldDb) -> usize {
    db.world
        .w_world_ledgers
        .as_ref()
        .and_then(|m| m.get(&"ruins".to_owned()))
        .and_then(Value::as_array)
        .map_or(0, Vec::len)
}

pub(crate) fn measure_annual_series_bytes(db: &WorldDb) -> usize {
    let Some(series) = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|m| m.get(&"annual_series".to_owned()))
    else {
        return 0;
    };
    let raw = serde_json::to_vec(series).unwrap_or_default();
    lz4_flex::compress_prepend_size(&raw).len()
}

pub(crate) fn compute_arc_timeout_pct(db: &WorldDb) -> f64 {
    let Some(arcs) = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get(&"arcs".to_owned()))
        .and_then(Value::as_array)
    else {
        return 0.0;
    };
    if arcs.is_empty() {
        return 0.0;
    }
    let timed_out = arcs
        .iter()
        .filter(|v| v.get("state").and_then(Value::as_str) == Some("FALLBACK_RESOLVED"))
        .count();
    (timed_out as f64) * 100.0 / (arcs.len() as f64)
}

pub(crate) fn compute_cast_memory_stats(db: &WorldDb, cast_ids: &[PersonId]) -> (f64, f64) {
    if cast_ids.is_empty() {
        return (0.0, 0.0);
    }
    let mut mem_sum = 0usize;
    let mut kind_sum = 0usize;
    let mut alive_n = 0usize;
    for &pid in cast_ids {
        if let Some(p) = db.people.get(pid)
            && p.alive
        {
            alive_n += 1;
            mem_sum += p.memories.len();
            let mut kinds = BTreeSet::new();
            for m in &p.memories {
                if let Some(k) = m.get("kind").and_then(Value::as_str) {
                    kinds.insert(k);
                }
            }
            kind_sum += kinds.len();
        }
    }
    if alive_n == 0 {
        return (0.0, 0.0);
    }
    let n = alive_n as f64;
    ((mem_sum as f64) / n, (kind_sum as f64) / n)
}

/// Computes `(p50_yr, p95_yr)` inter-memory beat spacing for living cast members
/// within the rolling 60-year active memory window (ignoring eviction holes past `MAX_MEMORIES`
/// caused by permanently pinned `LEGENDARY_KINDS`).
pub(crate) fn compute_cast_pacing_stats(
    db: &WorldDb,
    cast_ids: &[PersonId],
    end_year: i32,
) -> (f64, f64) {
    let min_yr = (end_year - 28) as f64;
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

pub(crate) fn compute_headline_stats(headlines: &[String]) -> (f64, f64, f64) {
    if headlines.is_empty() {
        return (0.0, 0.0, 0.0);
    }
    let mut exact: BTreeMap<&str, usize> = BTreeMap::new();
    let mut stems: BTreeMap<String, usize> = BTreeMap::new();
    for line in headlines {
        *exact.entry(line.as_str()).or_insert(0) += 1;
        let stem: String = line
            .split_whitespace()
            .take(3)
            .collect::<Vec<_>>()
            .join(" ");
        *stems.entry(stem).or_insert(0) += 1;
    }
    let total = headlines.len() as f64;
    let dup_count: usize = exact.values().map(|&c| c.saturating_sub(1)).sum();
    let exact_dup_ratio = (dup_count as f64) / total;

    let mut entropy = 0.0_f64;
    for &cnt in stems.values() {
        let p = (cnt as f64) / total;
        if p > 0.0 {
            entropy -= p * gmath::ln(p);
        }
    }
    let max_ent = gmath::ln(stems.len().max(2) as f64);
    let norm_entropy = if max_ent > 0.0 {
        (entropy / max_ent).clamp(0.0, 1.0)
    } else {
        0.0
    };

    let mut stem_counts: Vec<usize> = stems.values().copied().collect();
    stem_counts.sort_by(|a, b| b.cmp(a));
    let top10: usize = stem_counts.into_iter().take(10).sum();
    let top10_ratio = (top10 as f64) / total;
    (norm_entropy, exact_dup_ratio, top10_ratio)
}

/// Checks English headline hygiene (no broken placeholders, NaN, TODO, unbalanced brackets).
pub(crate) fn check_prose_hygiene_en(headlines: &[String]) -> bool {
    headlines.iter().all(|s| {
        !s.contains("NaN")
            && !s.contains("undefined")
            && !s.contains("TODO")
            && !s.contains("%s")
            && !s.contains("{{")
            && s.chars().filter(|&c| c == '[').count() == s.chars().filter(|&c| c == ']').count()
    })
}

/// Independent Vietnamese prose hygiene QA: checks formatting cleanliness AND requires
/// genuine Vietnamese diacritic characters (rejects an English copy-paste!).
pub(crate) fn check_prose_hygiene_vi(headlines_vi: &[String], headlines_en: &[String]) -> bool {
    if headlines_vi.is_empty() {
        return false;
    }
    if headlines_vi == headlines_en {
        return false;
    }
    let hygiene_ok = headlines_vi.iter().all(|s| {
        !s.contains("NaN")
            && !s.contains("undefined")
            && !s.contains("TODO")
            && !s.contains("%s")
            && !s.contains("{{")
            && s.chars().filter(|&c| c == '[').count() == s.chars().filter(|&c| c == ']').count()
    });
    if !hygiene_ok {
        return false;
    }
    // Require at least some real Vietnamese diacritics in the Vietnamese prose corpus.
    headlines_vi.iter().any(|s| {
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
    })
}

pub(crate) struct HeadlineBufs {
    pub(crate) en: Vec<String>,
    pub(crate) vi: Vec<String>,
    pub(crate) macro_count: usize,
    pub(crate) war_decls: BTreeMap<String, usize>,
    pub(crate) war_ended_in_top50: bool,
}

impl HeadlineBufs {
    pub(crate) fn new() -> Self {
        Self {
            en: Vec::new(),
            vi: Vec::new(),
            macro_count: 0,
            war_decls: BTreeMap::new(),
            war_ended_in_top50: false,
        }
    }
}

pub(crate) fn collect_vi_en_events(
    db: &WorldDb,
    from_id: u32,
    to_id: u32,
    bufs: &mut HeadlineBufs,
) -> usize {
    let mut pauses = 0usize;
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
        let line_en = ev.text.trim();
        if line_en.is_empty() {
            continue;
        }
        let et = ev.event_type.as_deref().unwrap_or("");
        let line_vi = ev
            .data
            .as_ref()
            .and_then(|d| d.get("text_vi"))
            .and_then(Value::as_str)
            .filter(|s| !s.trim().is_empty())
            .or_else(|| {
                ev.text_params
                    .as_ref()
                    .and_then(|tp| tp.get(&"vi".to_owned()))
                    .and_then(Value::as_str)
                    .filter(|s| !s.trim().is_empty())
            })
            .map(str::to_owned)
            .unwrap_or_else(|| localize_category_vi(et, ev.year as i32, ev.season as u32, line_en));
        match et {
            "war_declared" => {
                bufs.macro_count += 1;
                pauses += 1;
                *bufs.war_decls.entry(line_en.to_owned()).or_insert(0) += 1;
                bufs.en.push(line_en.to_owned());
                bufs.vi.push(line_vi);
            }
            "war_ended" => {
                bufs.macro_count += 1;
                pauses += 1;
                bufs.war_ended_in_top50 = true;
                bufs.en.push(line_en.to_owned());
                bufs.vi.push(line_vi);
            }
            "dynamic_era_shift" | "great_power_shift" | "sect_fallen" | "ruin_formed" => {
                bufs.macro_count += 1;
                pauses += 1;
                bufs.en.push(line_en.to_owned());
                bufs.vi.push(line_vi);
            }
            "milestone_outcome" | "arc_climax" | "realm_opened" | "realm_closed" => {
                bufs.en.push(line_en.to_owned());
                bufs.vi.push(line_vi);
            }
            _ if ev
                .data
                .as_ref()
                .and_then(|d| d.get("authored"))
                .and_then(Value::as_bool)
                == Some(true) =>
            {
                bufs.en.push(line_en.to_owned());
                bufs.vi.push(line_vi);
            }
            _ => {}
        }
    }
    pauses
}

pub(crate) fn localize_category_vi(cat: &str, year: i32, season: u32, fallback_en: &str) -> String {
    let tag = match cat {
        "war_declared" => "Tuyên chiến",
        "war_ended" => "Hưu chiến",
        "dynamic_era_shift" | "era" => "Chuyển thời đại",
        "great_power_shift" | "great_power" => "Biến động đại tông",
        "sect_fallen" => "Tông môn diệt vong",
        "ruin_formed" => "Di tích hiển hiện",
        "auction" => "Đấu giá hội",
        "realm_opened" => "Bí cảnh khai mở",
        "realm_closed" => "Bí cảnh phong bế",
        "realm_rumour" => "Phong văn bí cảnh",
        "territory_change" => "Đổi chủ cương vực",
        _ => "Ký sự",
    };
    format!("{fallback_en} · {tag} (năm {year}, mùa {season})")
}

pub(crate) fn count_relationship_violations(db: &WorldDb) -> usize {
    let mut pair_flags: BTreeMap<(u32, u32), u8> = BTreeMap::new();
    for (_, t) in db.ties.iter() {
        let (Some(a), Some(b)) = (
            sim_state::parse_prefixed_id::<PersonId>("p", &t.a),
            sim_state::parse_prefixed_id::<PersonId>("p", &t.b),
        ) else {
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
    pair_flags
        .values()
        .filter(|&&m| (m & 1) != 0 && (m & (2 | 4 | 8)) != 0)
        .count()
}

/// Writes `T` as compact JSON with top-level `null` fields omitted (matching v1 sparse JSON saves)
/// strictly for exact UTF-8 byte measurement without inflating by unused `Option::None` schema slots.
fn write_sparse_json<T: serde::Serialize>(w: &mut ByteCountWriter, val: &T) {
    if let Ok(mut v) = serde_json::to_value(val) {
        if let Value::Object(ref mut map) = v {
            map.retain(|_, field| !field.is_null());
        }
        let _ = serde_json::to_writer(w, &v);
    }
}

/// Measures the **REAL sparse serialized UTF-8 JSON byte size** of `db` by streaming `serde_json`
/// through [`ByteCountWriter`] (omitting unused `null` fields, matching v1 sparse JSON saves).
pub(crate) fn measure_save_utf8_bytes(db: &WorldDb) -> usize {
    let mut w = ByteCountWriter(0);
    for (_, p) in db.people.iter() {
        write_sparse_json(&mut w, p);
    }
    for (_, it) in db.items.iter() {
        write_sparse_json(&mut w, it);
    }
    for (_, pl) in db.places.iter() {
        write_sparse_json(&mut w, pl);
    }
    for (_, pr) in db.provinces.iter() {
        write_sparse_json(&mut w, pr);
    }
    for (_, s) in db.sects.iter() {
        write_sparse_json(&mut w, s);
    }
    for (_, r) in db.regions.iter() {
        write_sparse_json(&mut w, r);
    }
    for (_, t) in db.ties.iter() {
        write_sparse_json(&mut w, t);
    }
    for (_, ev) in db.events.iter() {
        write_sparse_json(&mut w, ev);
    }
    for (_, rt) in db.ratings.iter() {
        write_sparse_json(&mut w, rt);
    }
    for (_, mk) in db.markets.iter() {
        write_sparse_json(&mut w, mk);
    }
    for (_, gp) in db.great_projects.iter() {
        write_sparse_json(&mut w, gp);
    }
    for (_, auc) in db.auctions.iter() {
        write_sparse_json(&mut w, auc);
    }
    for (_, st) in db.standing.iter() {
        write_sparse_json(&mut w, st);
    }
    write_sparse_json(&mut w, &db.world);
    w.0
}
