//! Thread-safe immutable snapshot cache populated by `TemplateLibrary::from_game_data`.
//!
//! Keeps all legacy `sim-story` function signatures (`tick_s8_scripted(db, &[], ...)`,
//! `tick_s8_cast_life(db, &[], &[], ...)`, `default_templates()`) 100% backward-compatible
//! while immediately feeding real `GameData` tables (`256` scripted events, `246` cast /
//! `16` arrivals / `12` courtships / `154` scenarios, `225` quest templates, `36` interactions,
//! `1.25 MB` dialogue lines, `events_budgets`, `npc_emergent_arcs`, `npc_agency`, `dynamic_ages`).

use std::sync::{Arc, OnceLock, RwLock};

use sim_data::{
    CastLifeEventsDef, DynamicAgesDef, EventsBudgetsDef, GameData, NpcAgencyDef,
    NpcDialogueLinesDef, NpcEmergentArcsDef, NpcInteractionsDef, QuestRulesDef,
    ScriptedEventDef as DataScriptedEventDef,
};

use crate::cast_life::arrivals::{CastArrivalDef, CourtshipArcDef};
use crate::quests::generator::QuestTemplate;
use crate::scripted::ScriptedEventDef;

/// Immutable snapshot of narrative-domain `GameData` tables.
#[derive(Debug, Default)]
pub struct CachedStoryData {
    /// All converted scripted world events (`256`).
    pub scripted_events: Vec<ScriptedEventDef>,
    /// Raw `sim_data` scripted event definitions preserving full `mutations` maps.
    pub raw_scripted_events: Vec<DataScriptedEventDef>,
    /// All converted timed cast arrivals (`16`).
    pub cast_arrivals: Vec<CastArrivalDef>,
    /// All converted courtship arcs (`12`).
    pub courtship_arcs: Vec<CourtshipArcDef>,
    /// Full `cast_life_events.json` definition (`246` cast, `16` arrivals, `12` courtships, `154` scenarios).
    pub cast_life: CastLifeEventsDef,
    /// All converted quest templates (`225`).
    pub quest_templates: Vec<QuestTemplate>,
    /// Full `quest_rules.json` rules.
    pub quest_rules: QuestRulesDef,
    /// Full `npc_interactions.json` (`36` verbs).
    pub npc_interactions: NpcInteractionsDef,
    /// Full `npc_dialogue_lines.json` (`1.25 MB`).
    pub npc_dialogue_lines: NpcDialogueLinesDef,
    /// Full `events_budgets.json`.
    pub events_budgets: EventsBudgetsDef,
    /// Full `npc_agency.json`.
    pub npc_agency: NpcAgencyDef,
    /// Full `npc_emergent_arcs.json`.
    pub npc_emergent_arcs: NpcEmergentArcsDef,
    /// Full `dynamic_ages.json`.
    pub dynamic_ages: DynamicAgesDef,
}

fn cache_cell() -> &'static RwLock<Option<Arc<CachedStoryData>>> {
    static CELL: OnceLock<RwLock<Option<Arc<CachedStoryData>>>> = OnceLock::new();
    CELL.get_or_init(|| RwLock::new(None))
}

/// Captures an immutable snapshot of all narrative tables from `gd`.
///
/// Empty `GameData::empty()` bundles never overwrite a previously populated snapshot.
pub fn install_from_game_data(gd: &GameData) {
    let has_any = !gd.scripted_events.is_empty()
        || !gd.cast_life_events.featured_cast.is_empty()
        || !gd.quest_templates.is_empty()
        || !gd.npc_interactions.verbs.is_empty()
        || !gd.npc_dialogue_lines.lines.is_empty();
    if !has_any {
        return;
    }
    let snapshot = Arc::new(build_snapshot(gd));
    if let Ok(mut guard) = cache_cell().write() {
        *guard = Some(snapshot);
    }
}

/// Returns the currently installed immutable narrative snapshot, if `GameData` was loaded.
#[must_use]
pub fn get_cached_story_data() -> Option<Arc<CachedStoryData>> {
    cache_cell().read().ok().and_then(|g| g.clone())
}

/// Converts a `GameData` bundle into a [`CachedStoryData`] snapshot without modifying global state.
#[must_use]
pub fn build_snapshot(gd: &GameData) -> CachedStoryData {
    let raw_scripted_events: Vec<DataScriptedEventDef> = gd
        .scripted_events
        .iter()
        .map(|(_, _, e)| e.clone())
        .collect();
    let scripted_events = crate::scripted::convert_scripted_events(gd);
    let (cast_arrivals, courtship_arcs) = crate::cast_life::arrivals::convert_cast_life(gd);
    let quest_templates = crate::quests::generator::templates_from_game_data(gd);
    CachedStoryData {
        scripted_events,
        raw_scripted_events,
        cast_arrivals,
        courtship_arcs,
        cast_life: gd.cast_life_events.clone(),
        quest_templates,
        quest_rules: gd.quest_rules.clone(),
        npc_interactions: gd.npc_interactions.clone(),
        npc_dialogue_lines: gd.npc_dialogue_lines.clone(),
        events_budgets: gd.events_budgets.clone(),
        npc_agency: gd.npc_agency.clone(),
        npc_emergent_arcs: gd.npc_emergent_arcs.clone(),
        dynamic_ages: gd.dynamic_ages.clone(),
    }
}

/// Normalizes any story-layer tie op (`"pin_dao_lu"`, `"pin_ket_nghia"`, `"pin_su_do"`,
/// `"soft_friend"`, `"soft_rival"`, `"soft_enmity"`, `"soft_bond"`, `"soft_debt"`, `"debt"`,
/// `"pinned"`, `"soft"`) into the exact wire format accepted by
/// `sim_world::ties::tie_tick::parse_tie_op`, and enqueues it onto `db.world.w_tie_queue`.
pub fn enqueue_story_tie_op(
    db: &mut sim_state::WorldDb,
    raw_op: &str,
    a: sim_core::PersonId,
    b: sim_core::PersonId,
    strength: i64,
    abs_season: i64,
    cause_kind: &str,
) {
    use serde_json::json;
    if a == b {
        return;
    }
    let a_str = a.to_string();
    let b_str = b.to_string();
    let cause = json!({ "kind": cause_kind, "season": abs_season });
    match raw_op {
        "pinned" | "pin_dao_lu" | "dao_lu" => {
            sim_world::ties::enqueue_tie_op(
                db,
                "pinned",
                a,
                b,
                json!({
                    "a": a_str,
                    "b": b_str,
                    "pk": "dao_lu",
                    "allow_taboo": false,
                    "season": abs_season,
                }),
            );
        }
        "pin_ket_nghia" | "ket_nghia" => {
            sim_world::ties::enqueue_tie_op(
                db,
                "pinned",
                a,
                b,
                json!({
                    "a": a_str,
                    "b": b_str,
                    "pk": "ket_nghia",
                    "allow_taboo": false,
                    "season": abs_season,
                }),
            );
        }
        "pin_su_do" | "su_do" => {
            sim_world::ties::enqueue_tie_op(
                db,
                "pinned",
                a,
                b,
                json!({
                    "a": a_str,
                    "b": b_str,
                    "pk": "su_do",
                    "allow_taboo": false,
                    "season": abs_season,
                }),
            );
        }
        "pin_companion" | "companion" => {
            sim_world::ties::enqueue_tie_op(
                db,
                "pinned",
                a,
                b,
                json!({
                    "a": a_str,
                    "b": b_str,
                    "pk": "companion",
                    "allow_taboo": false,
                    "season": abs_season,
                }),
            );
        }
        "debt" | "soft_debt" => {
            sim_world::ties::enqueue_tie_op(
                db,
                "debt",
                a,
                b,
                json!({
                    "debtor": a_str,
                    "creditor": b_str,
                    "delta": strength.max(1),
                    "cause": cause,
                    "season": abs_season,
                }),
            );
        }
        other => {
            let sk = other.strip_prefix("soft_").unwrap_or(other);
            let mapped = match sk {
                "bond" | "soft" | "" => "friend",
                "rival" => "rival",
                "enmity" | "enemy" | "grudge" => "enmity",
                _ => "friend",
            };
            sim_world::ties::enqueue_tie_op(
                db,
                "soft",
                a,
                b,
                json!({
                    "holder": a_str,
                    "other": b_str,
                    "sk": mapped,
                    "delta": strength,
                    "cause": cause,
                    "season": abs_season,
                }),
            );
        }
    }
}

/// Maps a realm slug (`"luyen_khi"`, `"truc_co"`, ...) onto its numeric realm index (`0..=4`).
#[must_use]
pub fn realm_slug_to_index(slug: &str) -> i64 {
    match slug.trim().to_ascii_lowercase().as_str() {
        "luyen_khi" | "qi_refining" => 0,
        "truc_co" | "foundation" | "foundation_establishment" => 1,
        "ket_dan" | "core_formation" => 2,
        "nguyen_anh" | "nascent_soul" => 3,
        "hoa_than" | "deity_transformation" => 4,
        _ => 0,
    }
}

/// Maps a realm index (`0..=4`) onto its canonical slug (`"luyen_khi"`, ...).
#[must_use]
pub const fn realm_index_to_slug(realm_index: i64) -> &'static str {
    match realm_index {
        i if i <= 0 => "luyen_khi",
        1 => "truc_co",
        2 => "ket_dan",
        3 => "nguyen_anh",
        _ => "hoa_than",
    }
}

/// Reads the per-realm reward budget scalar from `events_budgets.json` (with safe defaults).
#[must_use]
pub fn realm_budget_value(budgets: &EventsBudgetsDef, realm_index: i64, key: &str) -> f64 {
    let slug = realm_index_to_slug(realm_index);
    let r_num = realm_index.clamp(0, 4).to_string();
    let rmap = budgets
        .per_realm
        .get(&slug.to_owned())
        .or_else(|| budgets.per_realm.get(&r_num));
    if let Some(m) = rmap {
        for cand in [key, "linh_thach_max"] {
            if let Some(val) = m.get(&cand.to_owned()).and_then(|v| v.as_f64())
                && val > 0.0
                && (cand == key || matches!(key, "linh_thach" | "lt_budget"))
            {
                return val;
            }
        }
    }
    match key {
        "linh_thach" | "linh_thach_max" | "lt_budget" => match realm_index.clamp(0, 4) {
            0 => 80.0,
            1 => 600.0,
            2 => 6_000.0,
            3 => 60_000.0,
            _ => 400_000.0,
        },
        "tu_vi" | "tu_vi_budget" => match realm_index.clamp(0, 4) {
            0 => 40.0,
            1 => 160.0,
            2 => 640.0,
            3 => 2_400.0,
            _ => 8_000.0,
        },
        "tu_vi_pct_max" => match realm_index.clamp(0, 4) {
            0 => 0.50,
            1 => 0.40,
            2 => 0.30,
            3 => 0.22,
            _ => 0.18,
        },
        _ => 0.0,
    }
}
