//! Day-1 border flashpoint grudges and personal rivalries for `turbulent_jianghu` /
//! `cataclysmic_chaos` worlds (`T-089`).
//!
//! Deterministic, idempotent, and consumes zero `session.rng` draws.

use std::collections::BTreeSet;

use serde_json::{Map, Value, json};
use sim_core::{GodotPcg32, IdKey, OrdMap, PersonId, SectId};
use sim_state::WorldDb;

use crate::bilingual::{BilingualEvent, log_bilingual};
use crate::demographics::s2_people::{fast_parse_province_id, fast_parse_region_id};
use crate::ties::enqueue_tie_op;

/// Summary of Day-1 tension flashpoints seeded for the active storyteller preset.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct Day1TensionReport {
    pub preset: String,
    pub seeded_pairs: Vec<(SectId, SectId)>,
    pub grudge_delta: f64,
    pub rivals_enqueued: usize,
}

fn preset_tension_params(preset: &str) -> Option<(&'static str, usize, f64, i64)> {
    match preset.trim().to_ascii_lowercase().as_str() {
        "turbulent_jianghu" | "turbulent" => Some(("turbulent_jianghu", 2, -25.0, 35)),
        "cataclysmic_chaos" | "chaotic" => Some(("cataclysmic_chaos", 3, -40.0, 50)),
        _ => None,
    }
}

fn build_region_adj(db: &WorldDb) -> OrdMap<u32, BTreeSet<u32>> {
    let mut adj: OrdMap<u32, BTreeSet<u32>> = OrdMap::new();
    for (_, prov) in db.provinces.iter() {
        let Some(rid_a) = fast_parse_region_id(&prov.region_id).map(|r| r.as_u32()) else {
            continue;
        };
        for nb in &prov.neighbours {
            let Some(np_id) = fast_parse_province_id(&nb.province) else {
                continue;
            };
            let Some(nprov) = db.provinces.get(np_id) else {
                continue;
            };
            let Some(rid_b) = fast_parse_region_id(&nprov.region_id).map(|r| r.as_u32()) else {
                continue;
            };
            if rid_a == rid_b {
                continue;
            }
            for (from, to) in [(rid_a, rid_b), (rid_b, rid_a)] {
                if let Some(set) = adj.get_mut(&from) {
                    set.insert(to);
                } else {
                    let mut set = BTreeSet::new();
                    set.insert(to);
                    adj.insert(from, set);
                }
            }
        }
    }
    adj
}

fn sect_region_ids(db: &WorldDb, sid: SectId) -> BTreeSet<u32> {
    let mut out = BTreeSet::new();
    let Some(s) = db.sects.get(sid) else {
        return out;
    };
    if let Some(rid) = s
        .region_id
        .as_deref()
        .and_then(fast_parse_region_id)
        .map(|r| r.as_u32())
    {
        out.insert(rid);
    }
    for rs in &s.regions {
        if let Some(rid) = fast_parse_region_id(rs).map(|r| r.as_u32()) {
            out.insert(rid);
        }
    }
    out
}

fn pick_sect_champion(db: &WorldDb, sid: SectId) -> Option<PersonId> {
    let sect_s = sid.to_string();
    db.living()
        .iter()
        .copied()
        .filter_map(|pid| {
            let p = db.people.get(pid)?;
            if !p.alive || p.is_player || p.is_beast {
                return None;
            }
            if p.sect_id.as_deref() != Some(sect_s.as_str()) {
                return None;
            }
            Some((p.realm_index, p.level, std::cmp::Reverse(pid.as_u32()), pid))
        })
        .max_by_key(|(r, lv, rev_id, _)| (*r, *lv, *rev_id))
        .map(|(_, _, _, pid)| pid)
}

fn collect_candidate_pairs(db: &WorldDb) -> [Vec<(SectId, SectId)>; 3] {
    let mut active: Vec<(SectId, bool, BTreeSet<u32>)> = db
        .sects
        .iter()
        .filter(|(_, s)| matches!(s.status.as_deref(), None | Some("active")))
        .map(|(sid, s)| {
            let is_great = s.kind.as_deref() == Some("great");
            (sid, is_great, sect_region_ids(db, sid))
        })
        .collect();
    active.sort_by_key(|(sid, _, _)| sid.get());

    let adj = build_region_adj(db);
    let mut tier_great_border = Vec::new();
    let mut tier_same_region = Vec::new();
    let mut tier_any = Vec::new();

    for i in 0..active.len() {
        let (sa, ga, ref ra) = active[i];
        for (sb, gb, rb) in &active[(i + 1)..] {
            let share_region = ra.iter().any(|r| rb.contains(r));
            let adjacent = ra.iter().any(|r| {
                adj.get(r)
                    .is_some_and(|nbs| nbs.iter().any(|nr| rb.contains(nr)))
            });
            if ga && *gb && (share_region || adjacent) {
                tier_great_border.push((sa, *sb));
            } else if share_region || adjacent {
                tier_same_region.push((sa, *sb));
            } else {
                tier_any.push((sa, *sb));
            }
        }
    }

    [tier_great_border, tier_same_region, tier_any]
}

fn apply_grudge_and_attitude(db: &mut WorldDb, a: SectId, b: SectId, grudge_delta: f64) {
    let b_s = b.to_string();
    if let Some(sa) = db.sects.get_mut(a) {
        let gr = sa.grudge.get_or_insert_with(|| Value::Object(Map::new()));
        if let Some(map) = gr.as_object_mut() {
            let cur = map.get(&b_s).and_then(Value::as_f64).unwrap_or(0.0);
            map.insert(b_s.clone(), json!((cur + grudge_delta).clamp(-100.0, 0.0)));
        }
        let att = sa.attitude.get_or_insert_with(|| Value::Object(Map::new()));
        if let Some(map) = att.as_object_mut() {
            let cur = map.get(&b_s).and_then(Value::as_f64).unwrap_or(0.0);
            map.insert(b_s, json!((cur + grudge_delta).clamp(-100.0, 100.0)));
        }
    }
}

/// Deterministically and idempotently seeds 2–3 Day-1 border flashpoint grudges and personal
/// champion rivalries when `db.world.w_storyteller_rules["preset"]` is `"turbulent_jianghu"`
/// (`2` pairs, `-25.0` grudge) or `"cataclysmic_chaos"` (`3` pairs, `-40.0` grudge).
///
/// Consumes zero `session.rng` draws and returns an empty report for other presets or if already
/// seeded (`w_world_ledgers["day1_tension_seeded"] == true`).
pub fn seed_turbulent_day1_tension(
    db: &mut WorldDb,
    game_seed: u64,
    year: i32,
    season: u32,
) -> Day1TensionReport {
    let already_seeded = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|wl| wl.get("day1_tension_seeded"))
        .and_then(Value::as_bool)
        == Some(true);
    if already_seeded {
        return Day1TensionReport::default();
    }
    let raw_preset = db
        .world
        .w_storyteller_rules
        .as_ref()
        .and_then(|r| r.get("preset"))
        .and_then(Value::as_str)
        .unwrap_or("");
    let Some((preset, target_pairs, grudge_delta, rival_delta)) = preset_tension_params(raw_preset)
    else {
        return Day1TensionReport::default();
    };

    let mut tiers = collect_candidate_pairs(db);
    if tiers.iter().all(Vec::is_empty) {
        return Day1TensionReport {
            preset: preset.to_owned(),
            ..Day1TensionReport::default()
        };
    }

    // Keyed Fisher-Yates strictly per tier (`great_border > same_region > any`, 0 `session.rng` draws).
    let mut lrng = GodotPcg32::keyed(game_seed, &format!("day1_tension:{preset}"));
    let mut pairs: Vec<(SectId, SectId)> = Vec::with_capacity(target_pairs);
    for tier in &mut tiers {
        if pairs.len() >= target_pairs {
            break;
        }
        let take_n = (target_pairs - pairs.len()).min(tier.len());
        for i in 0..take_n {
            let rem = tier.len() - i;
            if rem > 1 {
                let j = i + (lrng.randi_range(0, (rem - 1) as i32) as usize);
                tier.swap(i, j);
            }
        }
        pairs.extend_from_slice(&tier[..take_n]);
    }

    let mut rivals_enqueued = 0usize;
    let mut pair_labels = Vec::with_capacity(pairs.len());
    for &(sa, sb) in &pairs {
        apply_grudge_and_attitude(db, sa, sb, grudge_delta);
        apply_grudge_and_attitude(db, sb, sa, grudge_delta);
        let na = db
            .sects
            .get(sa)
            .map_or_else(|| sa.to_string(), |s| s.name.clone());
        let nb = db
            .sects
            .get(sb)
            .map_or_else(|| sb.to_string(), |s| s.name.clone());
        let mut people = vec![sa.to_string(), sb.to_string()];
        if let (Some(ca), Some(cb)) = (pick_sect_champion(db, sa), pick_sect_champion(db, sb))
            && ca != cb
        {
            enqueue_tie_op(
                db,
                "soft",
                ca,
                cb,
                json!({
                    "sk": "rival",
                    "delta": rival_delta,
                    "cause": { "kind": "border_dispute", "preset": preset }
                }),
            );
            people.push(ca.to_string());
            people.push(cb.to_string());
            rivals_enqueued += 1;
        }
        let mut data = Map::new();
        data.insert("preset".to_owned(), Value::String(preset.to_owned()));
        data.insert("sect_a".to_owned(), Value::String(sa.to_string()));
        data.insert("sect_b".to_owned(), Value::String(sb.to_string()));
        data.insert("grudge_delta".to_owned(), json!(grudge_delta));
        let mut places = Vec::new();
        for sid in [sa, sb] {
            if let Some(hq) = db
                .sects
                .get(sid)
                .and_then(|s| s.hq_place_id.as_deref())
                .filter(|s| !s.is_empty())
                && !places.iter().any(|p| p == hq)
            {
                places.push(hq.to_owned());
            }
        }
        let en =
            format!("Border tensions flare between {na} and {nb} as old grievances resurface.");
        let vi = format!("Biên giới giữa {na} và {nb} dậy sóng khi oán cừu cũ bùng phát.");
        let _ = log_bilingual(
            db,
            BilingualEvent {
                year: i64::from(year),
                season: i64::from(season),
                event_type: "day1_border_flashpoint".to_owned(),
                en,
                vi,
                people,
                places,
                data,
                news: true,
            },
        );
        pair_labels.push(Value::String(format!("{sa}:{sb}")));
    }

    let ledgers = db.world.w_world_ledgers.get_or_insert_with(OrdMap::new);
    ledgers.insert("day1_tension_seeded".to_owned(), Value::Bool(true));
    ledgers.insert(
        "day1_tension_preset".to_owned(),
        Value::String(preset.to_owned()),
    );
    ledgers.insert("day1_tension_pairs".to_owned(), Value::Array(pair_labels));

    Day1TensionReport {
        preset: preset.to_owned(),
        seeded_pairs: pairs,
        grudge_delta,
        rivals_enqueued,
    }
}
