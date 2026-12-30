//! Account-level Codex discovery writer & carryover sync (`T-087`, Rule 9 / ADR-0017).
//!
//! Writes monotonic `"seen"` -> `"known"` promotions directly into `session.knowledge[book]`
//! (`ACCOUNT_CODEX_KEYS`: `recipes`, `variants`, `secrets`, `cast`, `history`, `techniques`,
//! `items`, `beasts`, `herbs`) and increments `session.k_new_this_life` on first promotion
//! to `"known"`. Strictly gated on non-cheated, non-observer, non-sandbox Fated (`thien_dinh`)
//! lives so tainted/custom runs never pollute account Codex or discovery Karma.

use serde_json::{Map, Value};
use sim_data::{ItemRecord, PersonRecord};
use sim_state::{SessionState, WorldDb};

use crate::ticker::helpers_state::is_sandbox_authorized;
use crate::views::{extract_root_state, item_template_id, resolve_person_id};

/// Account-level Codex book keys persisted across clean `NewGame` runs (`ACCOUNT_CODEX_KEYS`).
pub const ACCOUNT_CODEX_BOOKS: &[&str] = &[
    "recipes",
    "variants",
    "secrets",
    "cast",
    "history",
    "techniques",
    "items",
    "beasts",
    "herbs",
];

fn level_rank(level: &str) -> u8 {
    match level {
        "seen" => 1,
        "known" => 2,
        _ => 0,
    }
}

fn value_level_rank(val: &Value) -> u8 {
    match val {
        Value::String(s) => level_rank(s.as_str()),
        Value::Bool(true) => 2,
        Value::Object(m) => m.get("level").and_then(Value::as_str).map_or(2, level_rank),
        _ => 0,
    }
}

/// Returns the stored discovery state (`""`, `"seen"`, or `"known"`) for `(book, entry_id)`
/// from `session.knowledge[book]`.
#[must_use]
pub fn codex_book_entry_level(session: &SessionState, book: &str, entry_id: &str) -> &'static str {
    let Some(bucket) = session.knowledge.get(book) else {
        return "";
    };
    match bucket {
        Value::Object(map) => match map.get(entry_id).map_or(0, value_level_rank) {
            2 => "known",
            1 => "seen",
            _ => "",
        },
        Value::Array(arr) if arr.iter().any(|v| v.as_str() == Some(entry_id)) => "known",
        _ => "",
    }
}

/// Rule 9 / ADR-0017 Codex writing gate: returns `true` only for an uncheated, non-observer,
/// non-sandbox Fated (`thien_dinh`) life with an active player record.
#[must_use]
pub fn can_write_codex(session: &SessionState, db: &WorldDb) -> bool {
    if session.cheated
        || is_sandbox_authorized(session, db)
        || matches!(session.playthrough_mode.as_str(), "observer" | "sandbox")
        || session.playthrough_status == "observer"
        || session.player_id.trim().is_empty()
    {
        return false;
    }
    resolve_person_id(None, session, db)
        .and_then(|pid| db.people.get(pid))
        .is_some_and(|p| p.birth_mode.as_deref() == Some("thien_dinh"))
}

/// Monotonic `"" -> "seen" -> "known"` promotion into `session.knowledge[book][entry_id]`.
/// Callers MUST verify Codex write eligibility first.
fn promote_codex_entry_unchecked(
    session: &mut SessionState,
    book: &str,
    entry_id: &str,
    level: &str,
) -> bool {
    let clean_id = entry_id.trim();
    let target_rank = level_rank(level);
    if clean_id.is_empty() || target_rank == 0 || !ACCOUNT_CODEX_BOOKS.contains(&book) {
        return false;
    }

    let cur_rank = level_rank(codex_book_entry_level(session, book, clean_id));
    if target_rank <= cur_rank {
        return false;
    }

    let mut map = match session.knowledge.get(book) {
        Some(Value::Object(existing)) => existing.clone(),
        Some(Value::Array(arr)) => {
            let mut m = Map::new();
            for v in arr {
                if let Some(s) = v.as_str().map(str::trim).filter(|s| !s.is_empty()) {
                    m.insert(s.to_owned(), Value::String("known".to_owned()));
                }
            }
            m
        }
        _ => Map::new(),
    };
    map.insert(clean_id.to_owned(), Value::String(level.to_owned()));
    session
        .knowledge
        .insert(book.to_owned(), Value::Object(map));

    if target_rank == 2 {
        session.k_new_this_life = session.k_new_this_life.saturating_add(1);
        return true;
    }
    false
}

/// Records a Codex discovery into `session.knowledge[book][entry_id]` (`ACCOUNT_CODEX_KEYS`)
/// with monotonic `"" -> "seen" -> "known"` promotion.
///
/// Returns `true` when `entry_id` was newly promoted to `"known"` (incrementing
/// `session.k_new_this_life` by `1`); returns `false` on gate refusal, invalid inputs,
/// `"seen"`-only promotion, or idempotent re-discovery.
pub fn record_codex_discovery(
    session: &mut SessionState,
    db: &WorldDb,
    book: &str,
    entry_id: &str,
    level: &str,
) -> bool {
    if !can_write_codex(session, db) {
        return false;
    }
    promote_codex_entry_unchecked(session, book, entry_id, level)
}

/// Records an uncovered or learned World History chronicle entry (`book = "history"`).
pub fn record_codex_history(
    session: &mut SessionState,
    db: &WorldDb,
    event_id: &str,
    level: &str,
) -> bool {
    record_codex_discovery(session, db, "history", event_id, level)
}

/// Records an encountered or owned beast/insect entry (`"{prefix}:{id}"`) into account Codex
/// (`book = "beasts"`, level `"known"`).
pub fn note_beast(session: &mut SessionState, db: &WorldDb, prefix: &str, id: &str) {
    let clean = id.trim();
    if clean.is_empty() {
        return;
    }
    let key = format!("{prefix}:{clean}");
    let _ = record_codex_discovery(session, db, "beasts", &key, "known");
}

/// Records all valid [`sim_core::ItemId`]s in `ids` into account Codex (`T-087`).
pub fn record_codex_item_ids(session: &mut SessionState, db: &WorldDb, ids: &[sim_core::ItemId]) {
    if !can_write_codex(session, db) {
        return;
    }
    for &iid in ids {
        if let Some(it) = db.items.get(iid) {
            record_codex_item(session, db, it);
        }
    }
}

/// Records Codex entries for an acquired/seen item (`named` -> `items`, `treasure` -> `items`,
/// `cong_phap` -> `techniques` seen, `herb` -> `herbs`).
pub fn record_codex_item(session: &mut SessionState, db: &WorldDb, it: &ItemRecord) {
    if !can_write_codex(session, db) {
        return;
    }
    if let Some(named) = it.named.as_deref().map(str::trim).filter(|s| !s.is_empty()) {
        let _ = record_codex_discovery(session, db, "items", named, "known");
        return;
    }
    match it.kind.as_deref() {
        Some("treasure") => {
            if let Some(tpl) = item_template_id(it) {
                let _ = record_codex_discovery(session, db, "items", tpl, "known");
            }
        }
        Some("cong_phap" | "manual") => {
            if let Some(tid) = it
                .tech_id
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
            {
                let _ = record_codex_discovery(session, db, "techniques", tid, "seen");
            }
        }
        Some("herb") => {
            if let Some(tpl) = item_template_id(it) {
                let _ = record_codex_discovery(session, db, "herbs", tpl, "known");
            }
        }
        Some("artifact") => {
            if let Some(base) = it.base.as_deref().map(str::trim).filter(|s| !s.is_empty()) {
                let _ = record_codex_discovery(session, db, "recipes", base, "seen");
            }
        }
        _ => {}
    }
}

/// Records all variant roots currently owned by the active player as `"known"`.
pub fn record_codex_player_variants(session: &mut SessionState, db: &WorldDb) {
    if !can_write_codex(session, db) {
        return;
    }
    let Some(pid) = resolve_person_id(None, session, db) else {
        return;
    };
    let Some(p) = db.people.get(pid) else {
        return;
    };
    let variants: Vec<String> = extract_root_state(p).variants.keys().cloned().collect();
    for vid in variants {
        let _ = record_codex_discovery(session, db, "variants", &vid, "known");
    }
}

/// Records a met fixed-cast NPC (`cast` seen) and any variant roots they bear (`variants` seen).
pub fn record_codex_cast_met(session: &mut SessionState, db: &WorldDb, npc: &PersonRecord) {
    if !can_write_codex(session, db) {
        return;
    }
    if let Some(ck) = npc
        .cast_key
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
    {
        let _ = record_codex_discovery(session, db, "cast", ck, "seen");
    }
    for vid in extract_root_state(npc).variants.keys() {
        let _ = record_codex_discovery(session, db, "variants", vid, "seen");
    }
}

fn promote_knowledge_secrets_unchecked(session: &mut SessionState) {
    let clue_slots: Vec<String> = session
        .knowledge
        .get("clues")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|c| {
                    c.get("slot")
                        .or_else(|| c.get("id"))
                        .and_then(Value::as_str)
                        .map(str::trim)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                })
                .collect()
        })
        .unwrap_or_default();
    for slot in clue_slots {
        let _ = promote_codex_entry_unchecked(session, "secrets", &slot, "seen");
    }
    let found_slots: Vec<String> = match session.knowledge.get("found") {
        Some(Value::Object(m)) => m.keys().cloned().collect(),
        Some(Value::Array(arr)) => arr
            .iter()
            .filter_map(Value::as_str)
            .map(str::to_owned)
            .collect(),
        _ => Vec::new(),
    };
    for slot in found_slots {
        let _ = promote_codex_entry_unchecked(session, "secrets", &slot, "known");
    }
}

/// Syncs `session.knowledge["clues"]` (`"seen"`) and `session.knowledge["found"]` (`"known"`)
/// into the account-level `"secrets"` Codex bucket.
pub fn record_codex_knowledge_secrets(session: &mut SessionState, db: &WorldDb) {
    if !can_write_codex(session, db) {
        return;
    }
    promote_knowledge_secrets_unchecked(session);
}

/// Flushes a fallen Fated (`thien_dinh`) predecessor's per-life secrets into the account-level
/// `"secrets"` Codex bucket even when succeeding after Watch-Then-Rebirth (`T-101`, `RC-W6AR6-08`).
pub fn record_codex_knowledge_secrets_for_predecessor(
    session: &mut SessionState,
    db: &WorldDb,
    old_pid: sim_core::PersonId,
) {
    if session.cheated
        || is_sandbox_authorized(session, db)
        || matches!(session.playthrough_mode.as_str(), "observer" | "sandbox")
    {
        return;
    }
    let fated = db
        .people
        .get(old_pid)
        .is_some_and(|p| p.birth_mode.as_deref() == Some("thien_dinh"));
    if !fated {
        return;
    }
    promote_knowledge_secrets_unchecked(session);
}

/// Records a learned/crafted recipe, diagram, blueprint, pattern, or formation (`book = "recipes"`).
pub fn note_recipe(session: &mut SessionState, db: &WorldDb, recipe_id: &str) {
    let _ = record_codex_discovery(session, db, "recipes", recipe_id, "known");
}

/// Records a learned technique / Cong Phap (`book = "techniques"`).
pub fn note_technique(session: &mut SessionState, db: &WorldDb, tech_id: &str) {
    let _ = record_codex_discovery(session, db, "techniques", tech_id, "known");
}

/// Records a discovered (`"seen"`) or harvested (`"known"`) herb (`book = "herbs"`).
pub fn note_herb(session: &mut SessionState, db: &WorldDb, herb_id: &str, level: &str) {
    let _ = record_codex_discovery(session, db, "herbs", herb_id, level);
}

/// Records a rumoured (`"seen"`) or found (`"known"`) secret (`book = "secrets"`).
pub fn note_secret(session: &mut SessionState, db: &WorldDb, slot: &str, level: &str) {
    let _ = record_codex_discovery(session, db, "secrets", slot, level);
}

/// Records a met NPC by [`sim_core::PersonId`] into `cast` (`"seen"`) and `variants` (`"seen"`).
pub fn note_met_npc_by_id(session: &mut SessionState, db: &WorldDb, npc_id: sim_core::PersonId) {
    if !can_write_codex(session, db) {
        return;
    }
    if let Some(npc) = db.people.get(npc_id) {
        record_codex_cast_met(session, db, npc);
    }
}

/// Parses an item-grant outcome line emitted by `sim-story` (`item:{kind}:{iid}`,
/// `build_piece:{iid}`, `plan_herb:{iid}`, or `breakthrough_pill:{iid}`) into an [`sim_core::ItemId`].
#[must_use]
pub fn parse_event_granted_item_id(line: &str) -> Option<sim_core::ItemId> {
    let raw = if let Some(rest) = line.strip_prefix("item:") {
        rest.rsplit_once(':').map(|(_, id)| id)?
    } else {
        line.strip_prefix("build_piece:")
            .or_else(|| line.strip_prefix("plan_herb:"))
            .or_else(|| line.strip_prefix("breakthrough_pill:"))?
    };
    crate::actions::parse_item_id(raw)
}

/// Records Codex entries for every item granted in `sim-story` [`ResolveOutcome::lines`].
pub fn record_codex_from_event_lines(session: &mut SessionState, db: &WorldDb, lines: &[String]) {
    if !can_write_codex(session, db) {
        return;
    }
    for line in lines {
        if let Some(iid) = parse_event_granted_item_id(line)
            && let Some(it) = db.items.get(iid)
        {
            record_codex_item(session, db, it);
        }
    }
}
