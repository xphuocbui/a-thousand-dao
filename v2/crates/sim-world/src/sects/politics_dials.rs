//! Leader trait & thriving dial-pull resolution (`NpcTraits.pulls`, `RC3B-P3-06`).
//!
//! Extracted from `sects/politics_relations.rs` to stay well under the 780-LOC cap.

use std::sync::Mutex;

use serde_json::Value;
use sim_core::{GodotPcg32, OrdMap};
use sim_data::{DataVal, GameData};
use sim_state::WorldDb;

use crate::demographics::s2_people::fast_parse_person_id;

const DIAL_KEYS_ARR: [&str; 5] = [
    "tax",
    "expansion",
    "openness",
    "war_readiness",
    "recruitment",
];

const DEFAULT_BOLD_ABS_SUM: f64 = 3.0;

#[derive(Debug, Default, Clone)]
struct TraitDialPull {
    dials: [f64; 5],
    thriving: [f64; 5],
    loyalty: f64,
    rebel_odds: Option<f64>,
    bold: bool,
    never_bold: bool,
    needs_halved: bool,
    fickle: bool,
}

#[derive(Debug, Clone)]
struct TraitPullsCacheEntry {
    bold_abs_sum: f64,
    map: OrdMap<String, TraitDialPull>,
}

static TRAIT_DIAL_PULLS_CACHE: Mutex<Option<TraitPullsCacheEntry>> = Mutex::new(None);

/// Seeds leader trait & thriving dial pulls from loaded `gd.traits` (`RC15-3B-P2-08`).
pub fn init_leader_trait_pulls_from_gd(gd: &GameData) {
    if gd.traits.is_empty() {
        return;
    }
    let bold_abs_sum = gd
        .sects_members
        .config
        .get("politics")
        .and_then(|p| p.get("bold_abs_sum"))
        .and_then(DataVal::as_f64)
        .filter(|v| v.is_finite() && *v > 0.0)
        .unwrap_or(DEFAULT_BOLD_ABS_SUM);
    let mut map: OrdMap<String, TraitDialPull> = OrdMap::new();
    for (_, tid, tdef) in gd.traits.iter() {
        let mut p = TraitDialPull::default();
        let mut any = false;
        if let Some(DataVal::Map(d)) = tdef.pulls.get("dials") {
            for (i, dk) in DIAL_KEYS_ARR.iter().enumerate() {
                if let Some(v) = d.get(*dk).and_then(DataVal::as_f64) {
                    p.dials[i] += v;
                    any = true;
                }
            }
        }
        if let Some(DataVal::Map(d)) = tdef.pulls.get("dial_when_thriving") {
            for (i, dk) in DIAL_KEYS_ARR.iter().enumerate() {
                if let Some(v) = d.get(*dk).and_then(DataVal::as_f64) {
                    p.thriving[i] += v;
                    any = true;
                }
            }
        }
        if let Some(loy) = tdef.pulls.get("loyalty").and_then(DataVal::as_f64) {
            p.loyalty += loy;
            any = true;
        }
        if let Some(ro) = tdef.pulls.get("rebel_odds").and_then(DataVal::as_f64)
            && ro.is_finite()
            && ro > 0.0
        {
            p.rebel_odds = Some(ro);
            any = true;
        }
        for (flag, slot) in [
            ("bold", &mut p.bold),
            ("never_bold", &mut p.never_bold),
            ("needs_halved", &mut p.needs_halved),
            ("fickle", &mut p.fickle),
        ] {
            if tdef.pulls.get(flag).and_then(DataVal::as_bool) == Some(true) {
                *slot = true;
                any = true;
            }
        }
        if any {
            map.insert(tid.to_owned(), p);
        }
    }
    if let Ok(mut guard) = TRAIT_DIAL_PULLS_CACHE.lock() {
        *guard = Some(TraitPullsCacheEntry { bold_abs_sum, map });
    }
}

fn fallback_trait_dial_pull(tid: &str) -> Option<TraitDialPull> {
    let mut p = TraitDialPull::default();
    match tid {
        "wrathful" => p.dials[3] = 1.0,
        "content" => p.dials[1] = -1.0,
        "ambitious" => p.dials[1] = 1.0,
        "renowned" => p.dials[4] = 1.0,
        "disgraced" => p.dials[4] = -1.0,
        "generous" => p.dials[0] = -1.0,
        "greedy" => p.dials[0] = 1.0,
        "hospitable" | "gregarious" => p.dials[2] = 1.0,
        "suspicious" | "reclusive" => p.dials[2] = -1.0,
        _ => return None,
    }
    Some(p)
}

fn collect_leader_trait_ids(leader: &sim_data::PersonRecord) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    let mut push = |s: &str| {
        if !s.is_empty() && !out.iter().any(|x| x == s) {
            out.push(s.to_owned());
        }
    };
    if let Some(nt) = leader.npc_traits.as_ref() {
        for s in nt
            .personality
            .iter()
            .chain(nt.fate.iter())
            .chain(nt.path.iter())
            .chain(nt.health.iter())
        {
            push(s);
        }
        for opt in [
            nt.calling.as_deref(),
            nt.upbringing.as_deref(),
            nt.lifestyle.as_deref(),
        ]
        .into_iter()
        .flatten()
        {
            push(opt);
        }
        for g in &nt.gained {
            push(&g.id);
        }
        if let Some(c) = nt.coping.as_ref() {
            push(&c.id);
        }
    }
    for tr in &leader.traits {
        if let Some(s) = tr.as_str() {
            push(s);
        }
    }
    out
}

/// Multiplies `base_odds` by leader trait `"rebel_odds"` pulls (`sect_politics.gd:6147`,
/// `traits.json`: `brave = 0.8`, `cautious = 1.3`, `RC16-3B-P2-04`).
pub(crate) fn leader_rebel_odds(db: &WorldDb, s: &sim_data::SectRecord, base_odds: f64) -> f64 {
    let Some(lid_s) = s.leader_id.as_deref() else {
        return base_odds;
    };
    let Some(pid) = fast_parse_person_id(lid_s) else {
        return base_odds;
    };
    let Some(leader) = db.people.get(pid).filter(|p| p.alive) else {
        return base_odds;
    };
    let cached = TRAIT_DIAL_PULLS_CACHE.lock().ok().and_then(|g| g.clone());
    let mut mult = 1.0_f64;
    for tid in collect_leader_trait_ids(leader) {
        let ro = match cached.as_ref() {
            Some(cache) => cache.map.get(&tid).and_then(|tp| tp.rebel_odds),
            None => match tid.as_str() {
                "brave" => Some(0.8),
                "cautious" => Some(1.3),
                _ => None,
            },
        };
        if let Some(v) = ro {
            mult *= v;
        }
    }
    (base_odds * mult).max(0.1)
}

/// Sums leader trait `"loyalty"` pulls for vassal loyalty updates (`sect_politics.gd:3986`, `RC15-3B-P2-08`).
pub(crate) fn leader_loyalty_pull(db: &WorldDb, s: &sim_data::SectRecord) -> f64 {
    let Some(lid_s) = s.leader_id.as_deref() else {
        return 0.0;
    };
    let Some(pid) = fast_parse_person_id(lid_s) else {
        return 0.0;
    };
    let Some(leader) = db.people.get(pid).filter(|p| p.alive) else {
        return 0.0;
    };
    let cached = TRAIT_DIAL_PULLS_CACHE.lock().ok().and_then(|g| g.clone());
    let mut sum = 0.0_f64;
    if let Some(ref cache) = cached {
        for tid in collect_leader_trait_ids(leader) {
            if let Some(tp) = cache.map.get(&tid) {
                sum += tp.loyalty;
            }
        }
    }
    if let Some(v) = leader
        .extras
        .get("sect_loyalty_pull")
        .and_then(Value::as_f64)
    {
        sum += v;
    }
    sum
}

/// Computes leader trait and thriving dial pulls, maximum step per season, and cautious halving
/// from cached `gd.traits` (`NpcTraits.pulls`, `RC15-3B-P2-08`) plus any `extras` overrides.
pub(crate) fn leader_dial_pulls(
    db: &WorldDb,
    s: &sim_data::SectRecord,
    next_state: &str,
    abs_season: i64,
    game_seed: u64,
) -> ([f64; 5], i64, bool) {
    let mut base_pulls = [0.0_f64; 5];
    let mut thriving_pulls = [0.0_f64; 5];
    let mut bold = false;
    let mut fickle = false;
    let mut needs_halved = false;
    let mut never_bold = false;
    let cached_entry = TRAIT_DIAL_PULLS_CACHE.lock().ok().and_then(|g| g.clone());
    let bold_abs_sum = cached_entry
        .as_ref()
        .map_or(DEFAULT_BOLD_ABS_SUM, |c| c.bold_abs_sum);
    if let Some(lid_s) = s.leader_id.as_deref()
        && let Some(pid) = fast_parse_person_id(lid_s)
        && let Some(leader) = db.people.get(pid)
        && leader.alive
    {
        for tid in collect_leader_trait_ids(leader) {
            match tid.as_str() {
                "bold" | "warlike" | "bloodthirsty" | "ambitious" => bold = true,
                "cautious" | "timid" => {
                    never_bold = true;
                    needs_halved = true;
                }
                "fickle" | "eccentric" => fickle = true,
                _ => {}
            }
            // Never inject fallback dial pulls when `gd.traits` was loaded (`RC15-3B-P2-08`).
            let tp_opt = match cached_entry.as_ref() {
                Some(cache) => cache.map.get(&tid).cloned(),
                None => fallback_trait_dial_pull(&tid),
            };
            if let Some(tp) = tp_opt {
                for di in 0..5 {
                    base_pulls[di] += tp.dials[di];
                    if next_state == "thriving" {
                        thriving_pulls[di] += tp.thriving[di];
                    }
                }
                bold |= tp.bold;
                never_bold |= tp.never_bold;
                needs_halved |= tp.needs_halved;
                fickle |= tp.fickle;
            }
        }
        if let Some(Value::Object(tr_dials)) = leader.extras.get("sect_dial_pulls") {
            for (di, dk) in DIAL_KEYS_ARR.iter().enumerate() {
                if let Some(v) = tr_dials.get(*dk).and_then(Value::as_f64) {
                    base_pulls[di] += v;
                }
            }
        }
    }
    // Check `bold_abs_sum` strictly on base leader trait pulls BEFORE `thriving`/`fickle` (`RC15-3B-P2-08`).
    let base_abs_sum: f64 = base_pulls.iter().map(|v| v.abs()).sum();
    let max_step = if (bold || base_abs_sum >= bold_abs_sum) && !never_bold {
        2
    } else {
        1
    };
    let mut pulls = [0.0_f64; 5];
    for di in 0..5 {
        pulls[di] = base_pulls[di] + thriving_pulls[di];
    }
    if next_state == "thriving"
        && let Some(Value::Object(th)) = s.extras.get("dial_when_thriving")
    {
        for (di, dk) in DIAL_KEYS_ARR.iter().enumerate() {
            if let Some(v) = th.get(*dk).and_then(Value::as_f64) {
                pulls[di] += v;
            }
        }
    }
    if fickle {
        let mut fr = GodotPcg32::keyed_str(&format!("fickle:{game_seed}:{}:{abs_season}", s.id));
        let idx = fr.rand_bounded(5) as usize;
        pulls[idx] += f64::from(fr.randi_range(-1, 1));
    }
    (pulls, max_step, needs_halved)
}
