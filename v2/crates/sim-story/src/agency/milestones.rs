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
    let mut candidates: Vec<(PersonId, bool, i64, String)> = Vec::new();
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
        let last_n = p
            .agent
            .as_ref()
            .and_then(|v| v.get("last_notable_season"))
            .and_then(Value::as_i64)
            .unwrap_or(-1);
        let lull = if last_n < 0 {
            16 + i64::from(pid.as_u32() % 9)
        } else {
            ctx.abs_season - last_n
        };
        // Zero-alloc per-actor cadence in [15, 23] seasons (3.75..5.75 yrs).
        let salt = pid
            .as_u32()
            .wrapping_mul(0x9E37_79B1)
            .wrapping_add((last_n.max(0) as u32).wrapping_mul(0x85EB_CA6B));
        let salt = salt ^ (salt >> 15);
        let target_wait = 15_i64 + i64::from(salt % 9);
        if lull >= target_wait {
            let is_sc = p.cast_key.as_deref().is_some_and(|s| !s.is_empty());
            candidates.push((pid, is_sc, last_n, p.name.clone()));
        }
    }
    candidates.sort_by(|a, b| a.2.cmp(&b.2).then_with(|| a.0.cmp_numeric(b.0)));

    for (pid, is_sc, _last_n, npc_name) in candidates {
        let mem_counts = {
            let Some(p) = db.people.get(pid) else {
                continue;
            };
            let mut counts = OrdMap::<String, u32>::new();
            for m in &p.memories {
                if let Some(mk) = m.get("kind").and_then(Value::as_str) {
                    let k = mk.trim().to_ascii_lowercase();
                    let prev = counts.get(&k).copied().unwrap_or(0);
                    counts.insert(k, prev + 1);
                }
            }
            counts
        };
        let mut lrng = GodotPcg32::keyed(
            ctx.seed,
            &format!("milestone:{}:{}:{}", pid, ctx.year, ctx.season),
        );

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

        // Sample chronicle news rows uniformly across all Special Cast names (zero top-10 stem skew on immortals).
        let emit_news = is_sc && lrng.rand_bounded(12) == 0;
        if emit_news {
            let (text_en, text_vi) =
                format_milestone_prose(&npc_name, pick.0, ctx.year, ctx.season);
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
                        text: text_en,
                        news: Some(true),
                        people: vec![Value::String(pid.to_string())],
                        data: Some(json!({ "text_vi": text_vi })),
                        ..EventRecord::default()
                    },
                );
                res.event_ids.push(eid);
            }
        }
    }
    res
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
