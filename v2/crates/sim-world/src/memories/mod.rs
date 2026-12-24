//! NPC memory storage, seasonal decay, life-ledger mirroring, and bounded trait evolution.
//!
//! Placed in `sim-world` to untie the legacy `agency` cycle. Preserves the frozen
//! cross-crate seam [`record_memory`] and [`query_memories`] used by `sim-story`.

use serde_json::{Value, json};
use sim_core::{GodotPcg32, PersonId};
use sim_data::PersonRecord;
use sim_state::WorldDb;

/// Maximum structured memory tuples retained per NPC (`#51` Rule 9).
pub const MAX_MEMORIES: usize = 16;
/// Maximum memories of the same kind against the exact same counterpart.
pub const MAX_MEMORIES_PER_COUNTERPART: usize = 2;
/// Maximum permanent compact life-ledger entries retained per Cast/Tier-0/1 NPC.
pub const MAX_LIFE_LEDGER: usize = 24;
/// Minimum cooldown between personality trait shifts (`60` seasons = `15` years).
pub const TRAIT_EVOLUTION_COOLDOWN_SEASONS: i64 = 60;
/// Minimum congruent memories granting elevated trait-shift probability.
pub const TRAIT_EVOLUTION_MIN_MEMORIES: usize = 2;
/// Formula B memory-bias lower clamp.
pub const MEMORY_BIAS_MIN: f64 = -0.15;
/// Formula B memory-bias upper clamp.
pub const MEMORY_BIAS_MAX: f64 = 0.25;
/// Maximum personality traits held per NPC.
pub const MAX_PERSONALITY_TRAITS: usize = 3;
/// Default age (in seasons) after which ordinary non-legendary memories decay.
pub const ORDINARY_MEMORY_MAX_AGE_SEASONS: i64 = 240;

/// Canonical supported memory kinds matching `npc_memories.gd:VALID_KINDS`.
pub const VALID_KINDS: &[&str] = &[
    "betrayal",
    "duel_win",
    "duel_defeat",
    "tribulation_scar",
    "relic_claim",
    "sect_fall",
    "forged_art",
    "forged_relic",
    "founded_clan",
    "took_protege",
    "usurped_elder",
    "ruin_pilgrimage",
    "dao_lu_bond",
    "arc_climax",
    "realm_breakthrough",
    "seclusion_insight",
    "alchemy_mastery",
    "holy_pilgrimage",
    "kin_fellowship",
    "sought_protege",
    "prestige_gain",
    "widowed",
    "divorced",
];

/// High-salience memory kinds preserved ahead of ordinary memories when trimming past 16.
pub const LEGENDARY_KINDS: &[&str] = &[
    "forged_art",
    "forged_relic",
    "founded_clan",
    "sect_fall",
    "tribulation_scar",
    "usurped_elder",
    "arc_climax",
    "realm_breakthrough",
    "relic_claim",
];

/// Appends a structured memory record onto `person_id`'s memory list (cross-crate seam).
pub fn record_memory(db: &mut WorldDb, person_id: PersonId, entry: Value) {
    if let Some(person) = db.people.get_mut(person_id) {
        person.memories.push(entry);
        trim_memories_in_place(&mut person.memories);
    }
}

/// Queries up to `limit` memories for `person_id`, optionally matching a `tag` or `kind` field.
#[must_use]
pub fn query_memories(
    db: &WorldDb,
    person_id: PersonId,
    tag_filter: Option<&str>,
    limit: usize,
) -> Vec<Value> {
    let Some(person) = db.people.get(person_id) else {
        return Vec::new();
    };
    person
        .memories
        .iter()
        .rev()
        .filter(|entry| match tag_filter {
            Some(tag) => entry
                .get("tag")
                .or_else(|| entry.get("kind"))
                .and_then(Value::as_str)
                .is_some_and(|s| s == tag),
            None => true,
        })
        .take(limit)
        .cloned()
        .collect()
}

/// Normalizes legacy memory kind aliases (`duel_loss` -> `duel_defeat`, etc.).
#[must_use]
pub fn normalize_memory_kind(raw: &str) -> &str {
    match raw {
        "duel_loss" => "duel_defeat",
        "bond_formed" => "dao_lu_bond",
        "spouse_died" => "widowed",
        other => other,
    }
}

/// Returns `true` when `kind` is a legendary/high-salience memory kind.
#[must_use]
pub fn is_legendary_kind(kind: &str) -> bool {
    let norm = normalize_memory_kind(kind);
    LEGENDARY_KINDS.contains(&norm)
}

/// Maps a memory kind to its permanent `life_ledger` kind and importance rank (`5..=10`).
#[must_use]
pub fn ledger_mapping(kind: &str) -> Option<(&'static str, i64)> {
    match normalize_memory_kind(kind) {
        "realm_breakthrough" => Some(("breakthrough", 8)),
        "usurped_elder" => Some(("sect_elder", 7)),
        "dao_lu_bond" => Some(("marriage", 10)),
        "widowed" => Some(("widowed", 10)),
        "divorced" => Some(("divorced", 10)),
        "betrayal" => Some(("betrayal", 8)),
        "arc_climax" => Some(("arc_climax", 9)),
        "forged_relic" => Some(("relic_forged", 10)),
        "forged_art" => Some(("forged_art", 10)),
        "relic_claim" => Some(("relic_claimed", 9)),
        "founded_clan" => Some(("lineage_founded", 10)),
        "sect_fall" => Some(("great_war", 8)),
        "ruin_pilgrimage" | "took_protege" | "seclusion_insight" | "alchemy_mastery"
        | "holy_pilgrimage" | "kin_fellowship" | "tribulation_scar" => {
            Some(("milestone_climax", 6))
        }
        _ => None,
    }
}

/// Parameters for [`record_structured_memory`].
#[derive(Debug, Clone)]
pub struct MemoryInput<'a> {
    pub kind: &'a str,
    pub event_id: &'a str,
    pub text_key: &'a str,
    pub counterpart: Option<PersonId>,
    pub year: i32,
    pub season: u32,
}

/// Records a structured memory with counterpart cap (`<= 2`), total cap (`<= 16`),
/// and optional Cast/Tier-0/1 mirroring to `life_ledger` (`<= 24`).
pub fn record_structured_memory(db: &mut WorldDb, person_id: PersonId, input: MemoryInput<'_>) {
    let norm = normalize_memory_kind(input.kind).to_owned();
    let abs_season = i64::from(input.year) * 4 + i64::from(input.season);
    let counterpart_str = input.counterpart.map(|c| c.to_string()).unwrap_or_default();
    let entry = json!({
        "kind": norm,
        "tag": norm,
        "event_id": input.event_id,
        "text_key": input.text_key,
        "counterpart": counterpart_str,
        "year": input.year,
        "season": input.season,
        "abs_season": abs_season,
        "legendary": is_legendary_kind(&norm),
    });
    let Some(person) = db.people.get_mut(person_id) else {
        return;
    };
    if !counterpart_str.is_empty() {
        enforce_counterpart_cap(&mut person.memories, &norm, &counterpart_str);
    }
    person.memories.push(entry);
    trim_memories_in_place(&mut person.memories);
    if is_ledger_eligible(person)
        && let Some((lkind, rank)) = ledger_mapping(&norm)
    {
        append_life_ledger_in_place(
            &mut person.life_ledger,
            &LedgerEntryInput {
                kind: lkind,
                importance: rank,
                event_id: input.event_id,
                text_key: input.text_key,
                year: input.year,
                season: input.season,
                other_id: &counterpart_str,
            },
        );
    }
}

/// Parameters for [`append_life_ledger`].
#[derive(Debug, Clone)]
pub struct LedgerEntryInput<'a> {
    pub kind: &'a str,
    pub importance: i64,
    pub event_id: &'a str,
    pub text_key: &'a str,
    pub year: i32,
    pub season: u32,
    pub other_id: &'a str,
}

/// Appends a permanent life-ledger entry directly (for example death or betrayal events).
pub fn append_life_ledger(db: &mut WorldDb, person_id: PersonId, input: &LedgerEntryInput<'_>) {
    if let Some(person) = db.people.get_mut(person_id) {
        append_life_ledger_in_place(&mut person.life_ledger, input);
    }
}

/// Decays stale ordinary non-legendary memories older than `max_age_seasons` for all living NPCs.
/// Returns the total number of expired memories removed.
pub fn decay_memories_season(db: &mut WorldDb, abs_season: i64, max_age_seasons: i64) -> usize {
    let living: Vec<PersonId> = db.living().to_vec();
    let max_age = max_age_seasons.max(1);
    let mut removed = 0usize;
    for pid in living {
        let Some(person) = db.people.get_mut(pid) else {
            continue;
        };
        if person.memories.is_empty() {
            continue;
        }
        let before = person.memories.len();
        person.memories.retain(|entry| {
            let kind = entry
                .get("kind")
                .or_else(|| entry.get("tag"))
                .and_then(Value::as_str)
                .unwrap_or("");
            if is_legendary_kind(kind)
                || entry
                    .get("legendary")
                    .and_then(Value::as_bool)
                    .unwrap_or(false)
            {
                return true;
            }
            let Some(m_abs) = entry.get("abs_season").and_then(Value::as_i64) else {
                return true;
            };
            abs_season.saturating_sub(m_abs) <= max_age
        });
        removed += before.saturating_sub(person.memories.len());
    }
    removed
}

/// Computes Formula B memory bias for a decision family, clamped to `[MEMORY_BIAS_MIN, MEMORY_BIAS_MAX]`.
#[must_use]
pub fn memory_bias(
    db: &WorldDb,
    person_id: PersonId,
    positive_kinds: &[&str],
    negative_kinds: &[&str],
) -> f64 {
    let Some(person) = db.people.get(person_id) else {
        return 0.0;
    };
    let mut score = 0.0_f64;
    for entry in &person.memories {
        let kind = entry
            .get("kind")
            .or_else(|| entry.get("tag"))
            .and_then(Value::as_str)
            .map(normalize_memory_kind)
            .unwrap_or("");
        if positive_kinds.contains(&kind) {
            score += 0.05;
        } else if negative_kinds.contains(&kind) {
            score -= 0.05;
        }
    }
    score.clamp(MEMORY_BIAS_MIN, MEMORY_BIAS_MAX)
}

/// Counts memories congruent with `trigger_kind` on `person_id`.
#[must_use]
pub fn congruent_memory_count(db: &WorldDb, person_id: PersonId, trigger_kind: &str) -> usize {
    let Some(person) = db.people.get(person_id) else {
        return 0;
    };
    let norm_trigger = normalize_memory_kind(trigger_kind);
    person
        .memories
        .iter()
        .filter(|entry| {
            let k = entry
                .get("kind")
                .or_else(|| entry.get("tag"))
                .and_then(Value::as_str)
                .map(normalize_memory_kind)
                .unwrap_or("");
            congruent_kinds_for(norm_trigger).contains(&k)
        })
        .count()
}

/// Attempts a deterministic FNV-1a keyed personality trait shift under the 60-season cooldown.
/// Returns `Some(new_trait)` if a trait changed. Zero `session.rng` draws.
pub fn maybe_evolve_personality_trait(
    db: &mut WorldDb,
    person_id: PersonId,
    trigger_kind: &str,
    abs_season: i64,
    game_seed: u64,
) -> Option<String> {
    let pool = trigger_trait_pool(normalize_memory_kind(trigger_kind));
    if pool.is_empty() {
        return None;
    }
    let congruent = congruent_memory_count(db, person_id, trigger_kind);
    let person = db.people.get_mut(person_id)?;
    if person.is_player || person.is_beast || !person.alive {
        return None;
    }
    if let Some(last) = person.last_trait_shift_season
        && abs_season.saturating_sub(last) < TRAIT_EVOLUTION_COOLDOWN_SEASONS
    {
        return None;
    }
    let prob = if congruent >= TRAIT_EVOLUTION_MIN_MEMORIES {
        0.35
    } else {
        0.10
    };
    let mut rng = GodotPcg32::keyed(
        game_seed,
        &format!("trait_shift:{person_id}:{abs_season}:{trigger_kind}"),
    );
    if f64::from(rng.randf()) >= prob {
        return None;
    }
    let pick = pool[rng.rand_bounded(pool.len() as u32) as usize];
    let pick_group = personality_exclusion_group(pick);

    let mut nt_obj = match person.npc_traits.take() {
        Some(Value::Object(map)) => map,
        _ => serde_json::Map::new(),
    };
    let mut list: Vec<String> = nt_obj
        .get("personality")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    if list.iter().any(|t| t == pick) {
        nt_obj.insert(
            "personality".to_owned(),
            Value::Array(list.into_iter().map(Value::String).collect()),
        );
        person.npc_traits = Some(Value::Object(nt_obj));
        return None;
    }
    if pick_group != 0 {
        list.retain(|existing| personality_exclusion_group(existing) != pick_group);
    }
    if list.len() >= MAX_PERSONALITY_TRAITS {
        let _ = list.remove(0);
    }
    list.push(pick.to_owned());
    nt_obj.insert(
        "personality".to_owned(),
        Value::Array(list.into_iter().map(Value::String).collect()),
    );
    person.npc_traits = Some(Value::Object(nt_obj));
    person.last_trait_shift_season = Some(abs_season);
    Some(pick.to_owned())
}

fn is_ledger_eligible(person: &PersonRecord) -> bool {
    if person.is_beast || person.is_player {
        return false;
    }
    if person.realm_index >= 2 || person.cast_key.as_deref().is_some_and(|s| !s.is_empty()) {
        return true;
    }
    matches!(
        person.sect_rank.as_deref(),
        Some("tong_chu" | "thai_thuong" | "pho_tong" | "pho_tong_chu" | "retired_head")
    )
}

fn enforce_counterpart_cap(memories: &mut Vec<Value>, norm_kind: &str, counterpart: &str) {
    let mut idxs = Vec::new();
    for (i, entry) in memories.iter().enumerate() {
        let k = entry
            .get("kind")
            .or_else(|| entry.get("tag"))
            .and_then(Value::as_str)
            .map(normalize_memory_kind)
            .unwrap_or("");
        let cp = entry
            .get("counterpart")
            .and_then(Value::as_str)
            .unwrap_or("");
        if k == norm_kind && cp == counterpart {
            idxs.push(i);
        }
    }
    while idxs.len() >= MAX_MEMORIES_PER_COUNTERPART {
        let remove_at = idxs.remove(0);
        memories.remove(remove_at);
        for idx in &mut idxs {
            *idx = idx.saturating_sub(1);
        }
    }
}

fn trim_memories_in_place(memories: &mut Vec<Value>) {
    while memories.len() > MAX_MEMORIES {
        let drop_pos = memories
            .iter()
            .position(|entry| {
                let k = entry
                    .get("kind")
                    .or_else(|| entry.get("tag"))
                    .and_then(Value::as_str)
                    .unwrap_or("");
                !is_legendary_kind(k)
                    && !entry
                        .get("legendary")
                        .and_then(Value::as_bool)
                        .unwrap_or(false)
            })
            .unwrap_or(0);
        memories.remove(drop_pos);
    }
}

fn append_life_ledger_in_place(ledger: &mut Vec<Value>, input: &LedgerEntryInput<'_>) {
    ledger.push(json!({
        "kind": input.kind,
        "importance": input.importance,
        "event_id": input.event_id,
        "text_key": input.text_key,
        "year": input.year,
        "season": input.season,
        "other": input.other_id,
    }));
    while ledger.len() > MAX_LIFE_LEDGER {
        let mut lowest_idx = 0usize;
        let mut lowest_imp = i64::MAX;
        for (idx, row) in ledger.iter().enumerate() {
            let imp = row.get("importance").and_then(Value::as_i64).unwrap_or(5);
            if imp < lowest_imp {
                lowest_imp = imp;
                lowest_idx = idx;
            }
        }
        ledger.remove(lowest_idx);
    }
}

fn congruent_kinds_for(norm_trigger: &str) -> &'static [&'static str] {
    match norm_trigger {
        "betrayal" => &["betrayal", "sect_fall", "duel_defeat"],
        "widowed" => &["widowed", "sect_fall", "betrayal"],
        "divorced" => &["divorced", "betrayal", "duel_defeat"],
        "duel_win" => &["duel_win", "arc_climax", "usurped_elder"],
        "duel_defeat" => &["duel_defeat", "betrayal", "tribulation_scar"],
        "tribulation_scar" => &["tribulation_scar", "duel_defeat", "ruin_pilgrimage"],
        "sect_fall" => &["sect_fall", "betrayal"],
        "dao_lu_bond" => &["dao_lu_bond", "took_protege", "founded_clan"],
        "realm_breakthrough" => &["realm_breakthrough", "forged_art", "seclusion_insight"],
        _ => &[],
    }
}

fn trigger_trait_pool(norm_trigger: &str) -> &'static [&'static str] {
    match norm_trigger {
        "betrayal" => &["paranoid", "vengeful", "cautious", "callous"],
        "duel_win" => &["brave", "warlike", "ambitious", "arrogant"],
        "duel_defeat" => &["cautious", "vengeful", "stubborn", "humble"],
        "tribulation_scar" => &["cautious", "calm", "patient", "reclusive"],
        "sect_fall" => &["vengeful", "paranoid", "pragmatic", "stubborn"],
        "dao_lu_bond" => &["loyal", "trusting", "compassionate", "forgiving"],
        "widowed" => &["calm", "cautious", "reclusive", "loyal"],
        "divorced" => &["cautious", "paranoid", "reclusive", "stubborn"],
        "realm_breakthrough" => &["calm", "ambitious", "patient", "diligent"],
        _ => &[],
    }
}

fn personality_exclusion_group(trait_id: &str) -> u8 {
    match trait_id {
        "brave" | "cautious" => 1,
        "calm" | "wrathful" => 2,
        "content" | "ambitious" => 3,
        "diligent" | "lazy" => 4,
        "forgiving" | "vengeful" => 5,
        "generous" | "greedy" => 6,
        "gregarious" | "reclusive" => 7,
        "honest" | "deceitful" => 8,
        "humble" | "arrogant" => 9,
        "just" | "arbitrary" => 10,
        "patient" | "impatient" => 11,
        "temperate" | "indulgent" => 12,
        "trusting" | "paranoid" => 13,
        "devout" | "pragmatic" => 14,
        "stubborn" | "fickle" => 15,
        "compassionate" | "callous" | "cruel" => 16,
        "warlike" | "peaceable" => 17,
        "loyal" | "faithless" => 18,
        _ => 0,
    }
}
