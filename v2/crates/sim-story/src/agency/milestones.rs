//! Notable / Special Cast milestones and diversity guards (`npc_milestones.gd` + `npc_agency_guards.gd`).

use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId, gmath};
use sim_data::{EventRecord, PersonRecord};
use sim_state::WorldDb;
use sim_world::{
    memories::record_memory,
    tick_ctx::{ActorClaims, TickCtx},
};

/// Canonical `ActorClaims` owner tag for active multi-season milestones (`RC6-04-P2-30`).
pub const MILESTONE_CLAIM_OWNER: &str = "milestone";
/// Default minimum duration in seasons for a milestone (`npc_agency.json`).
pub const DEFAULT_MILESTONE_DUR_MIN: i64 = 3;
/// Default maximum duration in seasons for a milestone (`npc_agency.json`).
pub const DEFAULT_MILESTONE_DUR_MAX: i64 = 6;

const MILESTONE_KINDS: &[(&str, &str)] = &[
    ("seclusion_trial", "seclusion_insight"),
    ("alchemy_grand_concoction", "alchemy_mastery"),
    ("pilgrimage_holy_peak", "holy_pilgrimage"),
    ("forge_signature_art_or_relic", "forged_relic"),
    ("take_protege", "took_protege"),
    ("found_branch_clan", "founded_clan"),
    ("ruin_pilgrimage", "ruin_pilgrimage"),
    ("usurp_elder_seat", "usurped_elder"),
    ("claim_sect_elder_seat", "usurped_elder"),
    ("avenge_fallen_kin", "duel_win"),
];

/// Returns all 10 authored milestone kind IDs (`RC4B-P2-26`).
#[must_use]
pub fn milestone_kind_ids() -> [&'static str; 10] {
    [
        "seclusion_trial",
        "alchemy_grand_concoction",
        "pilgrimage_holy_peak",
        "forge_signature_art_or_relic",
        "take_protege",
        "found_branch_clan",
        "ruin_pilgrimage",
        "usurp_elder_seat",
        "claim_sect_elder_seat",
        "avenge_fallen_kin",
    ]
}

/// Evaluates milestone cadence using the exported Special Cast low-diversity and quiet-life
/// acceleration helpers (`RC4B-P2-26`).
pub(crate) fn is_milestone_due(
    person: &PersonRecord,
    pid: PersonId,
    is_sc: bool,
    last_n: i64,
    abs_season: i64,
    seed: u64,
) -> bool {
    let low_div = is_cast_low_diversity(person, is_sc);
    let salt = pid
        .as_u32()
        .wrapping_mul(0x9E37_79B1)
        .wrapping_add((last_n.max(0) as u32).wrapping_mul(0x85EB_CA6B));
    let salt = salt ^ (salt >> 15);
    let base_wait = 15_i64 + i64::from(salt % 9);
    let eff_wait = effective_ms_lull_start(person, base_wait, is_sc);
    if last_n < 0 {
        return (abs_season + i64::from(pid.as_u32())).rem_euclid(eff_wait.max(1)) == 0;
    }
    let lull_s = (abs_season - last_n).max(0);
    let next_w = milestone_next_wait_season(last_n, base_wait, abs_season, is_sc, lull_s, low_div);
    if abs_season >= next_w {
        return true;
    }
    if is_sc {
        let p_trig = cast_quiet_trigger_prob(0.0, lull_s, lull_s, low_div);
        if p_trig > 0.0 {
            let mut h = sim_core::rng::FNV1A_32_OFFSET_BASIS;
            h = sim_core::rng::fnv1a_32_continue(h, b"ms_quiet:");
            h = crate::agency::ambition::hash_u64_dec(h, u64::from(pid.as_u32()));
            h = sim_core::rng::fnv1a_32_continue(h, b":");
            h = crate::agency::ambition::hash_i64_dec(h, abs_season);
            let mut lrng = GodotPcg32::from_seed(seed ^ u64::from(h));
            return f64::from(lrng.randf()) < p_trig;
        }
    }
    false
}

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
        "seclusion_trial" => mem_counts.contains_key("seclusion_insight"),
        "alchemy_grand_concoction" => mem_counts.contains_key("alchemy_mastery"),
        "pilgrimage_holy_peak" => mem_counts.contains_key("holy_pilgrimage"),
        "forge_signature_art_or_relic" => {
            mem_counts.contains_key("forged_art") || mem_counts.contains_key("forged_relic")
        }
        "take_protege" => {
            mem_counts.contains_key("took_protege") || mem_counts.contains_key("sought_protege")
        }
        "usurp_elder_seat" | "claim_sect_elder_seat" => mem_counts.contains_key("usurped_elder"),
        "found_branch_clan" => mem_counts.contains_key("founded_clan"),
        "ruin_pilgrimage" => mem_counts.contains_key("ruin_pilgrimage"),
        "avenge_fallen_kin" => {
            mem_counts.contains_key("duel_win") && mem_counts.contains_key("duel_defeat")
        }
        _ => false,
    }
}

/// Counts distinct non-empty memory `kind` strings recorded on `person`.
#[must_use]
pub fn distinct_mem_kinds_count(person: &PersonRecord) -> usize {
    let mut seen = OrdMap::<std::borrow::Cow<'_, str>, ()>::new();
    for entry in &person.memories {
        if let Some(raw) = entry.get("kind").and_then(Value::as_str).map(str::trim)
            && !raw.is_empty()
        {
            if raw.bytes().any(|b| b.is_ascii_uppercase()) {
                seen.insert(std::borrow::Cow::Owned(raw.to_ascii_lowercase()), ());
            } else {
                seen.insert(std::borrow::Cow::Borrowed(raw), ());
            }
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
        if has_discs && !seen.contains_key("took_protege") {
            return "disciple_guidance";
        }
        if has_kin && !seen.contains_key("kin_fellowship") {
            return "kin_moment";
        }
        if has_rivals && !seen.contains_key("duel_win") {
            return "rival_clash";
        }
        if has_sect_peers && !seen.contains_key("prestige_gain") {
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
    let living: Vec<PersonId> = db.living().to_vec();
    step_milestones_for(db, &living, ctx, &mut res);
    res
}

/// Executes milestones over a caller-provided pre-collected `living` slice (avoids extra scan).
pub fn step_milestones_for(
    db: &mut WorldDb,
    living: &[PersonId],
    ctx: &TickCtx,
    res: &mut MilestoneResult,
) {
    let mut claims = ActorClaims::default();
    let mut candidates: Vec<(PersonId, bool, i64)> = Vec::new();
    for &pid in living {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_beast || p.is_player {
            continue;
        }
        let is_sc = p.cast_key.as_deref().is_some_and(|s| !s.is_empty());
        let has_active_ms = p
            .agent
            .as_ref()
            .and_then(|v| v.get("milestone"))
            .is_some_and(Value::is_object);
        if has_active_ms {
            candidates.push((pid, is_sc, -1));
            continue;
        }
        if !is_sc && p.realm_index < 3 {
            continue;
        }
        let last_n = p
            .agent
            .as_ref()
            .and_then(|v| v.get("last_notable_season"))
            .and_then(Value::as_i64)
            .unwrap_or(-1);
        if is_milestone_due(p, pid, is_sc, last_n, ctx.abs_season, ctx.seed) {
            candidates.push((pid, is_sc, last_n));
        }
    }
    if candidates.is_empty() {
        return;
    }
    step_milestones_precollected(
        db,
        candidates,
        &mut claims,
        (DEFAULT_MILESTONE_DUR_MIN, DEFAULT_MILESTONE_DUR_MAX),
        ctx,
        res,
    );
}

pub(crate) fn step_milestones_precollected(
    db: &mut WorldDb,
    mut candidates: Vec<(PersonId, bool, i64)>,
    claims: &mut ActorClaims,
    dur_range: (i64, i64),
    ctx: &TickCtx,
    res: &mut MilestoneResult,
) {
    if candidates.is_empty() {
        return;
    }
    let dur_min = dur_range.0.max(1);
    let dur_max = dur_range.1.max(dur_min);
    candidates.sort_by(|a, b| a.2.cmp(&b.2).then_with(|| a.0.cmp_numeric(b.0)));

    for (pid, is_sc, _last_n) in candidates {
        // 1. Progress/complete any in-flight multi-season milestone (`RC6-04-P2-30`).
        let active_ms = db
            .people
            .get(pid)
            .and_then(|p| p.agent.as_ref())
            .and_then(|v| v.get("milestone"))
            .and_then(Value::as_object)
            .map(|m| {
                (
                    m.get("kind")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_owned(),
                    m.get("primary")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_owned(),
                    m.get("finish_season")
                        .and_then(Value::as_i64)
                        .unwrap_or(ctx.abs_season),
                    m.get("is_sc").and_then(Value::as_bool).unwrap_or(is_sc),
                )
            });
        if let Some((kind, primary, finish_season, ms_is_sc)) = active_ms {
            if ctx.abs_season < finish_season {
                continue;
            }
            claims.release(pid, Some(MILESTONE_CLAIM_OWNER));
            crate::agency::arcs::clear_persisted_actor_claim(db, pid, Some(MILESTONE_CLAIM_OWNER));
            res.resolved += 1;
            apply_milestone_lineage_hook(db, pid, &kind, ctx.year, ctx.season);
            record_memory(
                db,
                pid,
                json!({
                    "yr": ctx.year,
                    "s": ctx.season,
                    "kind": primary,
                    "tag": primary,
                    "milestone": kind,
                }),
            );
            let mut h = sim_core::rng::FNV1A_32_OFFSET_BASIS;
            h = sim_core::rng::fnv1a_32_continue(h, b"ms_done:");
            h = crate::agency::ambition::hash_u64_dec(h, u64::from(pid.as_u32()));
            h = sim_core::rng::fnv1a_32_continue(h, b":");
            h = crate::agency::ambition::hash_i64_dec(h, ctx.abs_season);
            let mut lrng = GodotPcg32::from_seed(ctx.seed ^ u64::from(h));
            let emit_news = ms_is_sc && lrng.rand_bounded(12) == 0;
            let news_name = if let Some(p) = db.people.get_mut(pid) {
                let ag_val = p
                    .agent
                    .get_or_insert_with(|| Value::Object(serde_json::Map::new()));
                if let Some(ag) = ag_val.as_object_mut() {
                    ag.remove("milestone");
                    // Keep `last_notable_season` refresh on completion (`npc_milestones.gd:2389,2696`).
                    ag.insert(
                        "last_notable_season".to_owned(),
                        Value::Number(ctx.abs_season.into()),
                    );
                }
                p.has_ledger_or_biography_milestone = Some(true);
                emit_news.then(|| p.name.clone())
            } else {
                None
            };
            if let Some(npc_name) = news_name {
                let (text_en, text_vi) =
                    format_milestone_prose(&npc_name, &kind, ctx.year, ctx.season);
                let raw_eid = db.alloc_id("events");
                if let Some(eid) = EventId::from_u32(raw_eid) {
                    let mut tp = OrdMap::new();
                    tp.insert("vi".to_owned(), Value::String(text_vi));
                    tp.insert("en".to_owned(), Value::String(text_en.clone()));
                    db.upsert_event(
                        eid,
                        EventRecord {
                            id: eid.to_string(),
                            year: i64::from(ctx.year),
                            season: i64::from(ctx.season),
                            event_type: Some("milestone_outcome".to_owned()),
                            kind: Some(kind),
                            text: text_en,
                            text_params: Some(tp),
                            news: Some(true),
                            people: vec![Value::String(pid.to_string())],
                            ..EventRecord::default()
                        },
                    );
                    res.event_ids.push(eid);
                }
            }
            continue;
        }

        // 2. Start a new multi-season milestone only when actor is unclaimed (`RC6-04-P2-30`).
        if claims.is_claimed(pid, None) {
            continue;
        }
        let mut seen_mask = 0_u16;
        let mut unseen_count = 0_usize;
        let mut unseen_buf = [0_usize; MILESTONE_KINDS.len()];
        {
            let Some(p) = db.people.get(pid) else {
                continue;
            };
            let has_sect = p.sect_id.as_deref().is_some_and(|s| !s.is_empty());
            for m in &p.memories {
                if let Some(mk) = m.get("kind").and_then(Value::as_str) {
                    for (idx, &(_, primary)) in MILESTONE_KINDS.iter().enumerate() {
                        if mk.eq_ignore_ascii_case(primary)
                            || (idx == 3 && mk.eq_ignore_ascii_case("forged_art"))
                            || (idx == 4 && mk.eq_ignore_ascii_case("sought_protege"))
                        {
                            seen_mask |= 1_u16 << idx;
                        }
                    }
                }
            }
            if !has_sect {
                // `usurp_elder_seat` (7) and `claim_sect_elder_seat` (8) require sect membership.
                seen_mask |= (1_u16 << 7) | (1_u16 << 8);
            }
        }
        for idx in 0..MILESTONE_KINDS.len() {
            if (seen_mask & (1_u16 << idx)) == 0 {
                unseen_buf[unseen_count] = idx;
                unseen_count += 1;
            }
        }

        let mut h = sim_core::rng::FNV1A_32_OFFSET_BASIS;
        h = sim_core::rng::fnv1a_32_continue(h, b"ms:");
        h = crate::agency::ambition::hash_u64_dec(h, u64::from(pid.as_u32()));
        h = sim_core::rng::fnv1a_32_continue(h, b":");
        h = crate::agency::ambition::hash_i64_dec(h, i64::from(ctx.year));
        h = sim_core::rng::fnv1a_32_continue(h, b":");
        h = crate::agency::ambition::hash_u64_dec(h, u64::from(ctx.season));
        let mut lrng = GodotPcg32::from_seed(ctx.seed ^ u64::from(h));

        let pick_idx = if unseen_count > 0 {
            unseen_buf[lrng.rand_bounded(unseen_count as u32) as usize]
        } else {
            const REPEATABLE: [usize; 6] = [0, 1, 2, 4, 6, 9];
            REPEATABLE[lrng.rand_bounded(REPEATABLE.len() as u32) as usize]
        };
        let pick = MILESTONE_KINDS[pick_idx];
        let dur = i64::from(lrng.randi_range(dur_min as i32, dur_max as i32)).max(1);
        let finish_season = ctx.abs_season + dur;
        if !claims.try_claim(pid, MILESTONE_CLAIM_OWNER, finish_season) {
            continue;
        }
        if let Some(p) = db.people.get_mut(pid) {
            let ag_val = p
                .agent
                .get_or_insert_with(|| Value::Object(serde_json::Map::new()));
            if let Some(ag) = ag_val.as_object_mut() {
                ag.insert(
                    "milestone".to_owned(),
                    json!({
                        "kind": pick.0,
                        "primary": pick.1,
                        "started_season": ctx.abs_season,
                        "finish_season": finish_season,
                        "is_sc": is_sc,
                    }),
                );
            }
            crate::agency::arcs::sync_persisted_actor_claim(
                db,
                pid,
                MILESTONE_CLAIM_OWNER,
                MILESTONE_CLAIM_OWNER,
                finish_season,
            );
            res.started += 1;
        } else {
            claims.release(pid, Some(MILESTONE_CLAIM_OWNER));
        }
    }
}

fn apply_milestone_lineage_hook(
    db: &mut WorldDb,
    pid: PersonId,
    kind: &str,
    year: i32,
    season: u32,
) {
    use crate::agency::dao_lineages::{
        KIND_BLOOD, KIND_SU_MON, RegisterLineageReq, add_renown, register_lineage,
    };
    let (blood_id, sumon_id) = db
        .people
        .get(pid)
        .map(|p| {
            (
                p.extras
                    .get("dao_lineage_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned(),
                p.extras
                    .get("su_mon_lineage_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned(),
            )
        })
        .unwrap_or_default();
    match kind {
        "found_branch_clan" => {
            let _ = register_lineage(
                db,
                &RegisterLineageReq {
                    founder_id: pid,
                    kind: KIND_BLOOD,
                    lineage_name: "",
                    founded_year: year,
                    sect_id: "",
                    initial_points: 25.0,
                    emit_event: false,
                    season,
                },
            );
        }
        "take_protege" => {
            if !sumon_id.is_empty() {
                let _ = add_renown(db, &sumon_id, 10.0);
            } else {
                let _ = register_lineage(
                    db,
                    &RegisterLineageReq {
                        founder_id: pid,
                        kind: KIND_SU_MON,
                        lineage_name: "",
                        founded_year: year,
                        sect_id: "",
                        initial_points: 15.0,
                        emit_event: false,
                        season,
                    },
                );
            }
        }
        _ => {
            if !blood_id.is_empty() {
                let _ = add_renown(db, &blood_id, 8.0);
            } else if !sumon_id.is_empty() {
                let _ = add_renown(db, &sumon_id, 8.0);
            }
        }
    }
}

fn format_milestone_prose(name: &str, kind: &str, year: i32, season: u32) -> (String, String) {
    let h = sim_core::fnv1a_32_str(&format!("ms_txt:{name}:{kind}:{year}:{season}")) as usize;
    match kind {
        "seclusion_trial" => match h % 4 {
            0 => (
                format!("{name} emerged from closed-door meditation sharper ({year})."),
                format!("{name} xuất quan sau kỳ bế quan năm {year}, khí tức trầm ổn."),
            ),
            1 => (
                format!("{name} quietly broke through an old bottleneck in {year}."),
                format!("{name} lặng lẽ phá vỡ bình cảnh tu luyện năm {year}."),
            ),
            2 => (
                format!("{name} finished a secluded trial by dawn ({year})."),
                format!("{name} viên mãn cuộc tĩnh tu khi bình minh lên năm {year}."),
            ),
            _ => (
                format!("{name} unsealed a quiet cave retreat after deep insight ({year})."),
                format!("{name} mở cửa động phủ sau kỳ ngộ đạo sâu năm {year}."),
            ),
        },
        "alchemy_grand_concoction" => match h % 3 {
            0 => (
                format!("{name} perfected a rare spirit pill at the furnace ({year})."),
                format!("{name} luyện thành linh đan quý bên đan lò năm {year}."),
            ),
            1 => (
                format!("{name} drew pure elixir from drifting smoke ({year})."),
                format!("{name} thu thành bảo đan giữa làn khói thuốc năm {year}."),
            ),
            _ => (
                format!("{name} completed a celebrated alchemy batch ({year})."),
                format!("{name} hoàn tất mẻ đan vang danh năm {year}."),
            ),
        },
        "pilgrimage_holy_peak" => match h % 3 {
            0 => (
                format!("{name} walked the cloud steps of a sacred peak ({year})."),
                format!("{name} hành hương lên thánh sơn năm {year}."),
            ),
            1 => (
                format!("{name} meditated beneath ancient peak bells ({year})."),
                format!("{name} tọa thiền dưới tiếng chuông thánh phong năm {year}."),
            ),
            _ => (
                format!("{name} returned changed from a high-mountain pilgrimage ({year})."),
                format!("{name} trở về sau chuyến hành hương tuyệt đỉnh năm {year}."),
            ),
        },
        "forge_signature_art_or_relic" => match h % 3 {
            0 => (
                format!("{name} tempered a signature relic until dusk ({year})."),
                format!("{name} tôi luyện linh bảo suốt chiều tà năm {year}."),
            ),
            1 => (
                format!("{name} inscribed a new spirit blade at the anvil ({year})."),
                format!("{name} khắc trận lên pháp khí mới bên đe năm {year}."),
            ),
            _ => (
                format!("{name} finished forging a treasured heirloom ({year})."),
                format!("{name} đúc thành bảo vật truyền thế năm {year}."),
            ),
        },
        "take_protege" => match h % 3 {
            0 => (
                format!("{name} accepted a promising new protégé ({year})."),
                format!("{name} thu nhận đệ tử chân truyền mới năm {year}."),
            ),
            1 => (
                format!("{name} swore in a young disciple beneath hall lanterns ({year})."),
                format!("{name} nhận môn đồ dưới ánh đèn đại điện năm {year}."),
            ),
            _ => (
                format!("{name} began passing down secret manuals to an heir ({year})."),
                format!("{name} bắt đầu truyền thụ tâm pháp cho hậu bối năm {year}."),
            ),
        },
        "found_branch_clan" => match h % 3 {
            0 => (
                format!("{name} raised banners for a new branch hall ({year})."),
                format!("{name} dựng cờ khai lập chi phái mới năm {year}."),
            ),
            1 => (
                format!("{name} consecrated an outer courtyard bearing new seals ({year})."),
                format!("{name} lập viện nhánh mang ấn ký mới năm {year}."),
            ),
            _ => (
                format!("{name} established a lineage seat across the ridge ({year})."),
                format!("{name} khai sơn lập nhánh bên sườn núi năm {year}."),
            ),
        },
        "usurp_elder_seat" | "claim_sect_elder_seat" => match h % 2 {
            0 => (
                format!("{name} claimed an elder seat inside the sect hall ({year})."),
                format!("{name} đoạt lấy ghế trưởng lão trong tông môn năm {year}."),
            ),
            _ => (
                format!("{name} ascended to senior hall authority in {year}."),
                format!("{name} bước lên vị trí trưởng lão chấp chưởng năm {year}."),
            ),
        },
        "avenge_fallen_kin" => match h % 2 {
            0 => (
                format!("{name} answered an old blood debt for fallen kin ({year})."),
                format!("{name} báo thù huyết hải cho thân quyến năm {year}."),
            ),
            _ => (
                format!("{name} hunted down a kin-slayer across the border ({year})."),
                format!("{name} truy sát kẻ thù diệt thân ngoài biên cảnh năm {year}."),
            ),
        },
        _ => match h % 3 {
            0 => (
                format!("{name} followed old maps into silent ruins ({year})."),
                format!("{name} lần theo cổ đồ vào di tích trầm mặc năm {year}."),
            ),
            1 => (
                format!("{name} studied weathered steles in a forgotten vault ({year})."),
                format!("{name} đọc bia đá cổ trong mật thất bị lãng quên năm {year}."),
            ),
            _ => (
                format!("{name} traced broken wards through ancient rubble ({year})."),
                format!("{name} dò trận văn cũ giữa phế tích cổ năm {year}."),
            ),
        },
    }
}
