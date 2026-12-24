//! Notable / Special Cast milestones and diversity guards (`npc_milestones.gd` + `npc_agency_guards.gd`).

use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId, gmath};
use sim_data::{EventRecord, PersonRecord};
use sim_state::WorldDb;
use sim_world::{memories::record_memory, tick_ctx::TickCtx};

const MILESTONE_KINDS: &[(&str, &str)] = &[
    ("seclusion_trial", "seclusion_insight"),
    ("alchemy_grand_concoction", "alchemy_mastery"),
    ("pilgrimage_holy_peak", "holy_pilgrimage"),
    ("forge_signature_art_or_relic", "forged_relic"),
    ("take_protege", "took_protege"),
    ("found_branch_clan", "founded_clan"),
    ("ruin_pilgrimage", "ruin_pilgrimage"),
];

/// Summary returned by [`step_milestones`].
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct MilestoneResult {
    /// Count of milestones initiated this season.
    pub started: usize,
    /// Count of milestones resolved this season.
    pub resolved: usize,
    /// Chronicle event IDs logged.
    pub event_ids: Vec<EventId>,
}

/// Returns `true` when `mem_counts` already contains the primary memory kind for `kind_id`.
#[must_use]
pub fn milestone_mem_already_seen(kind_id: &str, mem_counts: &OrdMap<String, u32>) -> bool {
    match kind_id {
        "seclusion_trial" => mem_counts.contains_key(&"seclusion_insight".to_owned()),
        "alchemy_grand_concoction" => mem_counts.contains_key(&"alchemy_mastery".to_owned()),
        "pilgrimage_holy_peak" => mem_counts.contains_key(&"holy_pilgrimage".to_owned()),
        "forge_signature_art_or_relic" => {
            mem_counts.contains_key(&"forged_art".to_owned())
                || mem_counts.contains_key(&"forged_relic".to_owned())
        }
        "take_protege" => {
            mem_counts.contains_key(&"took_protege".to_owned())
                || mem_counts.contains_key(&"sought_protege".to_owned())
        }
        "usurp_elder_seat" | "claim_sect_elder_seat" => {
            mem_counts.contains_key(&"usurped_elder".to_owned())
        }
        "found_branch_clan" => mem_counts.contains_key(&"founded_clan".to_owned()),
        "ruin_pilgrimage" => mem_counts.contains_key(&"ruin_pilgrimage".to_owned()),
        "avenge_fallen_kin" => {
            mem_counts.contains_key(&"duel_win".to_owned())
                && mem_counts.contains_key(&"duel_defeat".to_owned())
        }
        _ => false,
    }
}

/// Counts distinct non-empty memory `kind` strings recorded on `person`.
#[must_use]
pub fn distinct_mem_kinds_count(person: &PersonRecord) -> usize {
    let mut seen = OrdMap::<String, ()>::new();
    for entry in &person.memories {
        if let Some(mk) = entry
            .get("kind")
            .and_then(Value::as_str)
            .map(|s| s.trim().to_ascii_lowercase())
            && !mk.is_empty()
        {
            seen.insert(mk, ());
        }
    }
    seen.len()
}

/// Returns `true` when Special Cast NPC `person` holds fewer than `6` distinct memory kinds.
#[must_use]
pub fn is_cast_low_diversity(person: &PersonRecord, is_special_cast: bool) -> bool {
    is_special_cast && distinct_mem_kinds_count(person) < 6
}

/// Exact `0.65x` integer launch-wait interval while Special Cast NPC has `< 6` distinct memory kinds.
#[must_use]
pub fn effective_ms_lull_start(
    person: &PersonRecord,
    base_lull_start: i64,
    is_special_cast: bool,
) -> i64 {
    if is_cast_low_diversity(person, is_special_cast) {
        ((base_lull_start * 13) / 20).max(4)
    } else {
        base_lull_start
    }
}

/// Deterministic wake-up season matching `NpcAgencyGuards.milestone_next_wait_season_for`.
#[must_use]
pub fn milestone_next_wait_season(
    anchor: i64,
    eff_lull_start: i64,
    season_abs: i64,
    is_sc: bool,
    quiet_sc: i64,
    low_div: bool,
) -> i64 {
    let eff_wait = if is_sc && low_div {
        ((eff_lull_start * 13) / 20).max(4)
    } else {
        eff_lull_start
    };
    let mut next_w = anchor + eff_wait;
    if is_sc {
        let t56 = if low_div { 36 } else { 56 };
        let t72 = if low_div { 46 } else { 72 };
        let lull_min = if low_div { 5 } else { 8 };
        let reach56 = season_abs + (t56 - quiet_sc).max(0);
        let w_alt56 = (anchor + lull_min).max(reach56);
        let w_alt72 = season_abs + (t72 - quiet_sc).max(0);
        next_w = next_w.min(w_alt56.min(w_alt72));
    }
    next_w
}

/// Deterministic quiet-life cast trigger probability matching `NpcAgencyGuards.cast_quiet_trigger_prob_for`.
#[must_use]
pub fn cast_quiet_trigger_prob(base_p_trig: f64, quiet_s: i64, lull_s: i64, low_div: bool) -> f64 {
    let t72 = if low_div { 46 } else { 72 };
    let t56 = if low_div { 36 } else { 56 };
    let lull_min = if low_div { 5 } else { 8 };
    if quiet_s >= t72 {
        return 1.0;
    }
    let mut p = base_p_trig;
    if quiet_s >= t56 && lull_s >= lull_min && p < 0.50 {
        p = 0.50;
    }
    if low_div && lull_s >= 10 && p < 0.06 {
        p = 0.06;
    }
    gmath::clamp_f64(p, 0.0, 0.95)
}

/// Selects relational lull beat kind preferring unseen memory kinds when `< 6` kinds recorded.
#[must_use]
pub fn pick_rel_lull_kind(
    person: &PersonRecord,
    has_discs: bool,
    has_rivals: bool,
    has_kin: bool,
    has_sect_peers: bool,
) -> &'static str {
    let mut seen = OrdMap::<String, ()>::new();
    for entry in &person.memories {
        if let Some(mk) = entry
            .get("kind")
            .and_then(Value::as_str)
            .map(|s| s.trim().to_ascii_lowercase())
            && !mk.is_empty()
        {
            seen.insert(mk, ());
        }
    }
    if seen.len() < 6 {
        if has_discs && !seen.contains_key(&"took_protege".to_owned()) {
            return "disciple_guidance";
        }
        if has_kin && !seen.contains_key(&"kin_fellowship".to_owned()) {
            return "kin_moment";
        }
        if has_rivals && !seen.contains_key(&"duel_win".to_owned()) {
            return "rival_clash";
        }
        if has_sect_peers && !seen.contains_key(&"prestige_gain".to_owned()) {
            return "sect_drama";
        }
    }
    if has_discs {
        "disciple_guidance"
    } else if has_rivals {
        "rival_clash"
    } else if has_kin {
        "kin_moment"
    } else if has_sect_peers {
        "sect_drama"
    } else {
        ""
    }
}

/// Executes one season of Special Cast / high-tier NPC milestones using keyed local RNG.
pub fn step_milestones(db: &mut WorldDb, ctx: &TickCtx) -> MilestoneResult {
    let mut res = MilestoneResult::default();
    let mut candidates: Vec<PersonId> = Vec::with_capacity(5);
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !(p.alive
            && !p.is_beast
            && !p.is_player
            && (p.cast_key.as_deref().is_some_and(|s| !s.is_empty()) || p.realm_index >= 3))
        {
            continue;
        }
        if candidates.len() < 4 || pid.cmp_numeric(candidates[3]).is_lt() {
            candidates.push(pid);
            candidates.sort_by(|a, b| a.cmp_numeric(*b));
            if candidates.len() > 4 {
                candidates.pop();
            }
        }
    }

    for pid in candidates {
        let (is_sc, mem_counts, last_notable) = {
            let Some(p) = db.people.get(pid) else {
                continue;
            };
            let sc = p.cast_key.as_deref().is_some_and(|s| !s.is_empty());
            let mut counts = OrdMap::<String, u32>::new();
            for m in &p.memories {
                if let Some(mk) = m.get("kind").and_then(Value::as_str) {
                    let k = mk.trim().to_ascii_lowercase();
                    let prev = counts.get(&k).copied().unwrap_or(0);
                    counts.insert(k, prev + 1);
                }
            }
            let last_n = p
                .agent
                .as_ref()
                .and_then(|v| v.get("last_notable_season"))
                .and_then(Value::as_i64)
                .unwrap_or(-1);
            (sc, counts, last_n)
        };
        let lull = if last_notable < 0 {
            16
        } else {
            ctx.abs_season - last_notable
        };
        let low_div = is_sc && mem_counts.len() < 6;
        let prob = cast_quiet_trigger_prob(0.04, lull, lull, low_div);
        let mut lrng = GodotPcg32::keyed(
            ctx.seed,
            &format!("milestone:{}:{}:{}", pid, ctx.year, ctx.season),
        );
        if f64::from(lrng.randf()) >= prob {
            continue;
        }

        // Prefer unseen milestone kinds when low diversity (`AC-NA-19`).
        let mut unseen: Vec<(&str, &str)> = MILESTONE_KINDS
            .iter()
            .copied()
            .filter(|(kid, _)| !milestone_mem_already_seen(kid, &mem_counts))
            .collect();
        if unseen.is_empty() {
            unseen = MILESTONE_KINDS.to_vec();
        }
        let pick = unseen[lrng.rand_bounded(unseen.len() as u32) as usize];
        res.started += 1;
        res.resolved += 1;

        record_memory(
            db,
            pid,
            json!({
                "yr": ctx.year,
                "s": ctx.season,
                "kind": pick.1,
                "tag": pick.1,
                "milestone": pick.0,
            }),
        );
        if let Some(p) = db.people.get_mut(pid) {
            let mut ag = p
                .agent
                .as_ref()
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            ag.insert(
                "last_notable_season".to_owned(),
                Value::Number(ctx.abs_season.into()),
            );
            p.agent = Some(Value::Object(ag));
            p.has_ledger_or_biography_milestone = Some(true);
        }

        let raw_eid = db.alloc_id("events");
        if let Some(eid) = EventId::from_u32(raw_eid) {
            db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(ctx.year),
                    season: i64::from(ctx.season),
                    event_type: Some("milestone_outcome".to_owned()),
                    kind: Some(pick.0.to_owned()),
                    text: format!("milestone:{pid}:{}", pick.0),
                    news: Some(is_sc),
                    people: vec![Value::String(pid.to_string())],
                    ..EventRecord::default()
                },
            );
            res.event_ids.push(eid);
        }
    }
    res
}
