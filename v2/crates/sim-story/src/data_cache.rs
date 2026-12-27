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
use crate::story_facts::StoryFacts;

#[path = "trait_grant.rs"]
mod trait_grant;
pub(crate) use trait_grant::{grant_coping_trait, grant_person_trait, grant_person_trait_with_gd};

/// Immutable snapshot of narrative-domain `GameData` tables.
#[derive(Debug, Default, Clone)]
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
    /// Loaded `l10n/{en,zh_CN}/npc_dialogue_lines.json` overlays (populated via [`install_dialogue_overlays`]).
    pub dialogue_overlays: sim_rules::text::DialogueOverlays,
    /// Shared Tier-2 localization overlays (`O(1)` cloneable; `IC-W17-M1-02` / `IC-W17-M2-03`).
    pub l10n_overlays: Arc<sim_data::Tier2L10nStore>,
    /// Rule facts (realm ladder, traits, Ways, items, price bands) consulted without `GameData`.
    pub facts: StoryFacts,
}

fn dialogue_overlays_cell() -> &'static RwLock<Option<Arc<sim_rules::text::DialogueOverlays>>> {
    static CELL: OnceLock<RwLock<Option<Arc<sim_rules::text::DialogueOverlays>>>> = OnceLock::new();
    CELL.get_or_init(|| RwLock::new(None))
}

/// Installs loaded English / Simplified Chinese `npc_dialogue_lines` overlays into the cache.
pub fn install_dialogue_overlays(overlays: sim_rules::text::DialogueOverlays) {
    let arc = Arc::new(overlays.clone());
    if let Ok(mut guard) = dialogue_overlays_cell().write() {
        *guard = Some(arc);
    }
    if let Ok(mut guard) = cache_cell().write()
        && let Some(existing) = guard.as_ref()
    {
        let mut updated = (**existing).clone();
        updated.dialogue_overlays = overlays;
        *guard = Some(Arc::new(updated));
    }
}

/// Loads `l10n/{en,zh_CN}/npc_dialogue_lines.json` from `source` and installs it in the cache.
///
/// # Errors
///
/// Returns the overlay loader's error when a present overlay file cannot be parsed.
pub fn load_and_install_dialogue_overlays(
    source: &dyn sim_data::AssetSource,
) -> sim_core::SimResult<sim_rules::text::DialogueOverlays> {
    let mut loader = sim_data::L10nOverlayLoader::new();
    let overlays = sim_rules::text::DialogueOverlays::load(source, &mut loader)?;
    install_dialogue_overlays(overlays.clone());
    Ok(overlays)
}

/// Returns the currently installed dialogue overlays (or empty default when not yet loaded).
#[must_use]
pub fn get_dialogue_overlays() -> Arc<sim_rules::text::DialogueOverlays> {
    static EMPTY: OnceLock<Arc<sim_rules::text::DialogueOverlays>> = OnceLock::new();
    dialogue_overlays_cell()
        .read()
        .ok()
        .and_then(|g| g.clone())
        .unwrap_or_else(|| {
            Arc::clone(EMPTY.get_or_init(|| Arc::new(sim_rules::text::DialogueOverlays::default())))
        })
}

fn cache_cell() -> &'static RwLock<Option<Arc<CachedStoryData>>> {
    static CELL: OnceLock<RwLock<Option<Arc<CachedStoryData>>>> = OnceLock::new();
    CELL.get_or_init(|| RwLock::new(None))
}

fn template_lib_cell() -> &'static RwLock<Option<Arc<crate::events::stories::TemplateLibrary>>> {
    static CELL: OnceLock<RwLock<Option<Arc<crate::events::stories::TemplateLibrary>>>> =
        OnceLock::new();
    CELL.get_or_init(|| RwLock::new(None))
}

/// Caches a populated [`crate::events::stories::TemplateLibrary`] so post-release calls to
/// `TemplateLibrary::from_game_data` return the cached templates (`RC4A-P2-01`).
pub(crate) fn install_template_library(lib: &crate::events::stories::TemplateLibrary) {
    if let Ok(mut guard) = template_lib_cell().write() {
        *guard = Some(Arc::new(lib.clone()));
    }
}

/// Returns a clone of the cached [`crate::events::stories::TemplateLibrary`], if installed.
#[must_use]
pub(crate) fn get_cached_template_library() -> Option<crate::events::stories::TemplateLibrary> {
    template_lib_cell()
        .read()
        .ok()
        .and_then(|g| g.as_ref().map(|arc| (**arc).clone()))
}

/// Captures an immutable snapshot of all narrative tables from `gd`.
///
/// Empty `GameData::empty()` bundles never overwrite a previously populated snapshot.
/// Post-`release_template_library_duplicates()` bundles (all 8 core narrative tables empty)
/// never clobber an already populated cache, while genuine partial bundles merge non-empty
/// tables onto the existing snapshot.
pub fn install_from_game_data(gd: &GameData) {
    if gd.templates_released {
        if gd.l10n_overlays.loaded_domain_count() > 0
            && let Ok(mut guard) = cache_cell().write()
            && let Some(existing) = guard.as_ref()
        {
            let mut updated = (**existing).clone();
            updated.l10n_overlays = Arc::clone(&gd.l10n_overlays);
            *guard = Some(Arc::new(updated));
        }
        return;
    }
    let has_core_narrative = !gd.stories.is_empty()
        || !gd.story_events.is_empty()
        || !gd.events_hooks.hooks.is_empty()
        || !gd.events_hooks.templates.is_empty()
        || !gd.events_templates.templates.is_empty()
        || !gd.events_cultivation.templates.is_empty()
        || !gd.scripted_events.is_empty()
        || !gd.cast_life_events.featured_cast.is_empty()
        || !gd.cast_life_events.timed_arrivals.is_empty()
        || !gd.cast_life_events.courtship_arcs.is_empty()
        || !gd.cast_life_events.scenarios.is_empty()
        || !gd.npc_dialogue_lines.lines.is_empty();
    let has_aux = !gd.quest_templates.is_empty()
        || !gd.quest_rules.config.is_empty()
        || !gd.npc_interactions.verbs.is_empty()
        || !gd.events_budgets.per_realm.is_empty()
        || !gd.events_budgets.config.is_empty()
        || !gd.npc_agency.config.is_empty()
        || !gd.npc_emergent_arcs.families.is_empty()
        || !gd.dynamic_ages.archetypes.is_empty()
        || !gd.realms.is_empty()
        || !gd.dao_ways.is_empty()
        || !gd.traits.is_empty()
        || !gd.dao_do_capabilities.is_empty()
        || !gd.character_attributes.sections.is_empty()
        || !gd.great_projects.kinds.is_empty()
        || !gd.crafting_diagrams.diagrams.is_empty()
        || !gd.tribulation_rules.config.is_empty()
        || gd.l10n_overlays.loaded_domain_count() > 0;
    if !has_core_narrative && !has_aux {
        return;
    }
    let existing = cache_cell().read().ok().and_then(|g| g.clone());
    if let Some(prev) = existing {
        let merged = Arc::new(merge_snapshot(&prev, gd));
        if let Ok(mut guard) = cache_cell().write() {
            *guard = Some(merged);
        }
        return;
    }
    let snapshot = Arc::new(build_snapshot(gd));
    if let Ok(mut guard) = cache_cell().write() {
        *guard = Some(snapshot);
    }
}

fn merge_snapshot(prev: &CachedStoryData, gd: &GameData) -> CachedStoryData {
    let mut out = prev.clone();
    if !gd.scripted_events.is_empty() {
        out.raw_scripted_events = gd
            .scripted_events
            .iter()
            .map(|(_, _, e)| e.clone())
            .collect();
        out.scripted_events = crate::scripted::convert_scripted_events(gd);
    }
    let has_cast = !gd.cast_life_events.featured_cast.is_empty()
        || !gd.cast_life_events.timed_arrivals.is_empty()
        || !gd.cast_life_events.courtship_arcs.is_empty()
        || !gd.cast_life_events.scenarios.is_empty();
    if has_cast {
        let (cast_arrivals, courtship_arcs) = crate::cast_life::arrivals::convert_cast_life(gd);
        out.cast_arrivals = cast_arrivals;
        out.courtship_arcs = courtship_arcs;
        out.cast_life = gd.cast_life_events.clone();
    }
    if !gd.quest_templates.is_empty() {
        out.quest_templates = crate::quests::generator::templates_from_game_data(gd);
    }
    if !gd.quest_rules.config.is_empty() {
        out.quest_rules = gd.quest_rules.clone();
    }
    if !gd.npc_interactions.verbs.is_empty() {
        out.npc_interactions = gd.npc_interactions.clone();
    }
    if !gd.npc_dialogue_lines.lines.is_empty() {
        out.npc_dialogue_lines = gd.npc_dialogue_lines.clone();
    }
    if !gd.events_budgets.per_realm.is_empty() || !gd.events_budgets.config.is_empty() {
        out.events_budgets = gd.events_budgets.clone();
    }
    if !gd.npc_agency.config.is_empty() {
        out.npc_agency = gd.npc_agency.clone();
    }
    if !gd.npc_emergent_arcs.families.is_empty() {
        out.npc_emergent_arcs = gd.npc_emergent_arcs.clone();
    }
    if !gd.dynamic_ages.archetypes.is_empty() {
        out.dynamic_ages = gd.dynamic_ages.clone();
    }
    if gd.l10n_overlays.loaded_domain_count() > 0 {
        out.l10n_overlays = Arc::clone(&gd.l10n_overlays);
    }
    merge_story_facts(&mut out.facts, gd);
    out
}

fn merge_story_facts(dst: &mut StoryFacts, gd: &GameData) {
    let f = StoryFacts::from_game_data(gd);
    let (r, fr) = (&mut dst.rules, f.rules);
    macro_rules! m {
        ($ok:expr, $d:expr, $s:expr) => {
            if $ok {
                $d = $s;
            }
        };
    }
    m!(!fr.realms.is_empty(), r.realms, fr.realms);
    m!(
        !fr.cultivation_realms_meta.sections.is_empty(),
        r.cultivation_realms_meta,
        fr.cultivation_realms_meta
    );
    m!(
        !fr.dao_constants.baseline.is_empty() || fr.dao_constants.dao_glimpse_realm_min > 0,
        r.dao_constants,
        fr.dao_constants
    );
    m!(
        !fr.dao_do_capabilities.is_empty(),
        r.dao_do_capabilities,
        fr.dao_do_capabilities
    );
    m!(!fr.dao_do_map.nodes.is_empty(), r.dao_do_map, fr.dao_do_map);
    m!(
        !fr.dao_do_tree.name.is_empty() || fr.dao_do_tree.tree_breakthrough_k > 0,
        r.dao_do_tree,
        fr.dao_do_tree
    );
    m!(
        !fr.dao_do_masteries.groups.is_empty(),
        r.dao_do_masteries,
        fr.dao_do_masteries
    );
    m!(
        !fr.dao_do_side_trees.templates.is_empty(),
        r.dao_do_side_trees,
        fr.dao_do_side_trees
    );
    m!(!fr.dao_ways.is_empty(), r.dao_ways, fr.dao_ways);
    m!(
        !fr.character_attributes.sections.is_empty(),
        r.character_attributes,
        fr.character_attributes
    );
    m!(
        !fr.character_elements.elements.is_empty(),
        r.character_elements,
        fr.character_elements
    );
    m!(
        !fr.character_stat_labels.labels.is_empty(),
        r.character_stat_labels,
        fr.character_stat_labels
    );
    m!(
        !fr.character_edges.sections.is_empty(),
        r.character_edges,
        fr.character_edges
    );
    m!(!fr.traits.is_empty(), r.traits, fr.traits);
    m!(
        !fr.traits_meta.config.is_empty() || !fr.traits_meta.opposed_v2.is_empty(),
        r.traits_meta,
        fr.traits_meta
    );
    m!(
        !fr.world_names.surnames.is_empty(),
        r.world_names,
        fr.world_names
    );
    m!(!fr.named_items.is_empty(), r.named_items, fr.named_items);
    m!(
        !fr.items_artifacts.bases.is_empty() || !fr.items_artifacts.equip.is_empty(),
        r.items_artifacts,
        fr.items_artifacts
    );
    m!(!fr.items_sets.sets.is_empty(), r.items_sets, fr.items_sets);
    m!(
        !fr.items_cong_phap.templates.is_empty(),
        r.items_cong_phap,
        fr.items_cong_phap
    );
    m!(
        !fr.items_herbs.herbs.is_empty(),
        r.items_herbs,
        fr.items_herbs
    );
    m!(
        !fr.items_materials.is_empty(),
        r.items_materials,
        fr.items_materials
    );
    m!(
        !fr.items_recipes.recipes.is_empty(),
        r.items_recipes,
        fr.items_recipes
    );
    m!(
        !fr.items_treasures.is_empty(),
        r.items_treasures,
        fr.items_treasures
    );
    m!(
        !fr.combat_effects.is_empty(),
        r.combat_effects,
        fr.combat_effects
    );
    m!(!fr.combat_bases.is_empty(), r.combat_bases, fr.combat_bases);
    m!(!fr.combat_items.is_empty(), r.combat_items, fr.combat_items);
    m!(
        !fr.crafting_diagrams.diagrams.is_empty(),
        r.crafting_diagrams,
        fr.crafting_diagrams
    );
    m!(
        !fr.crafting_formations.formations.is_empty(),
        r.crafting_formations,
        fr.crafting_formations
    );
    m!(
        !fr.crafting_talismans.talismans.is_empty(),
        r.crafting_talismans,
        fr.crafting_talismans
    );
    m!(
        !fr.creatures_linh_thu.config.is_empty(),
        r.creatures_linh_thu,
        fr.creatures_linh_thu
    );
    m!(
        !fr.creatures_linh_trung.config.is_empty(),
        r.creatures_linh_trung,
        fr.creatures_linh_trung
    );
    m!(
        !fr.events_budgets.config.is_empty() || !fr.events_budgets.per_realm.is_empty(),
        r.events_budgets,
        fr.events_budgets
    );
    m!(
        !fr.great_projects.kinds.is_empty(),
        r.great_projects,
        fr.great_projects
    );
    m!(
        !fr.world_generation.sections.is_empty(),
        r.world_generation,
        fr.world_generation
    );
    m!(
        !gd.tribulation_rules.config.is_empty(),
        r.tribulation_rules,
        gd.tribulation_rules.clone()
    );
    m!(!f.ways.is_empty(), dst.ways, f.ways);
    m!(!f.cast_wants.is_empty(), dst.cast_wants, f.cast_wants);
    m!(!f.cast_secrets.is_empty(), dst.cast_secrets, f.cast_secrets);
    m!(!f.price_min.is_empty(), dst.price_min, f.price_min);
    m!(!f.price_max.is_empty(), dst.price_max, f.price_max);
    m!(!f.hooks.is_empty(), dst.hooks, f.hooks);
    m!(
        !f.diagram_manual_base_value.is_empty(),
        dst.diagram_manual_base_value,
        f.diagram_manual_base_value
    );
}

/// Returns the currently installed immutable narrative snapshot, if `GameData` was loaded.
#[must_use]
pub fn get_cached_story_data() -> Option<Arc<CachedStoryData>> {
    cache_cell().read().ok().and_then(|g| g.clone())
}

/// Returns the installed snapshot, or a shared empty one whose rules fall back to v1 defaults.
#[must_use]
pub fn story_data() -> Arc<CachedStoryData> {
    static EMPTY: OnceLock<Arc<CachedStoryData>> = OnceLock::new();
    get_cached_story_data()
        .unwrap_or_else(|| Arc::clone(EMPTY.get_or_init(|| Arc::new(CachedStoryData::default()))))
}

/// Converts a `GameData` bundle into a [`CachedStoryData`] snapshot without modifying global state.
#[must_use]
pub fn build_snapshot(gd: &GameData) -> CachedStoryData {
    if gd.templates_released
        && let Some(cached) = get_cached_story_data()
    {
        let mut out = (*cached).clone();
        if gd.l10n_overlays.loaded_domain_count() > 0 {
            out.l10n_overlays = Arc::clone(&gd.l10n_overlays);
        }
        return out;
    }
    let raw_scripted_events: Vec<DataScriptedEventDef> = gd
        .scripted_events
        .iter()
        .map(|(_, _, e)| e.clone())
        .collect();
    let scripted_events = crate::scripted::convert_scripted_events(gd);
    let (cast_arrivals, courtship_arcs) = crate::cast_life::arrivals::convert_cast_life(gd);
    let quest_templates = crate::quests::generator::templates_from_game_data(gd);
    let mut facts = StoryFacts::from_game_data(gd);
    if !gd.tribulation_rules.config.is_empty() {
        facts.rules.tribulation_rules = gd.tribulation_rules.clone();
    }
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
        dialogue_overlays: (*get_dialogue_overlays()).clone(),
        l10n_overlays: Arc::clone(&gd.l10n_overlays),
        facts,
    }
}

/// Options controlling [`enqueue_story_tie_op_opts`].
#[derive(Debug, Clone, Copy)]
pub struct StoryTieOpts<'a> {
    /// Tie strength or signed debt delta.
    pub strength: i64,
    /// Current absolute season.
    pub abs_season: i64,
    /// Cause tag stored inside `cause.kind`.
    pub cause_kind: &'a str,
    /// Whether taboo relationships (kin / `su_do`) may be pinned.
    pub allow_taboo: bool,
    /// Whether this pinned bond is authored/story-driven (bypasses Rule 6 notable gate).
    pub authored: bool,
    /// Whether a `dao_lu` pin may override an existing celibacy/widow vow.
    pub allow_vow_break: bool,
    /// Whether a soft tie delta (`rival`/`enmity`) carries deed authority to override a stronger
    /// existing `friend` tie (`RC16-4A-P1-04` / `sim-world/src/ties/ties_ops.rs:594`).
    pub deed: bool,
}

/// Normalizes any story-layer tie op (`"pin_dao_lu"`, `"pin_ket_nghia"`, `"pin_su_do"`,
/// `"pin_kin"`, `"soft_friend"`, `"soft_rival"`, `"soft_enmity"`, `"soft_bond"`, `"soft_debt"`,
/// `"debt"`, `"pinned"`, `"soft"`) into the exact wire format accepted by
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
    enqueue_story_tie_op_opts(
        db,
        raw_op,
        a,
        b,
        StoryTieOpts {
            strength,
            abs_season,
            cause_kind,
            allow_taboo: false,
            authored: true,
            allow_vow_break: false,
            deed: false,
        },
    );
}

/// Variant of [`enqueue_story_tie_op`] forwarding `allow_taboo`, `authored`, and
/// `allow_vow_break` for pinned bonds while preserving signed `"debt"` deltas and rejecting
/// unknown soft tie kinds.
pub fn enqueue_story_tie_op_opts(
    db: &mut sim_state::WorldDb,
    raw_op: &str,
    a: sim_core::PersonId,
    b: sim_core::PersonId,
    opts: StoryTieOpts<'_>,
) {
    let StoryTieOpts {
        strength,
        abs_season,
        cause_kind,
        allow_taboo,
        authored,
        allow_vow_break,
        deed,
    } = opts;
    use serde_json::json;
    if a == b {
        return;
    }
    let a_str = a.to_string();
    let b_str = b.to_string();
    let cause = json!({ "kind": cause_kind, "season": abs_season });
    match raw_op {
        "pinned" | "pin_dao_lu" | "dao_lu" | "pin_ket_nghia" | "ket_nghia" | "pin_su_do"
        | "su_do" | "pin_kin" | "kin" | "pin_companion" | "companion" => {
            let pk = match raw_op {
                "pinned" | "pin_dao_lu" | "dao_lu" => "dao_lu",
                "pin_ket_nghia" | "ket_nghia" => "ket_nghia",
                "pin_su_do" | "su_do" => "su_do",
                "pin_kin" | "kin" => "kin",
                _ => "companion",
            };
            let mut payload = json!({
                "a": a_str,
                "b": b_str,
                "pk": pk,
                "allow_taboo": allow_taboo,
                "authored": authored,
                "allow_vow_break": allow_vow_break,
                "season": abs_season,
            });
            if pk != "dao_lu"
                && let Some(obj) = payload.as_object_mut()
            {
                obj.remove("allow_vow_break");
            }
            sim_world::ties::enqueue_tie_op(db, "pinned", a, b, payload);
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
                    "delta": strength,
                    "cause": cause,
                    "season": abs_season,
                }),
            );
        }
        other => {
            let sk = other.strip_prefix("soft_").unwrap_or(other);
            let mapped = match sk {
                "friend" | "bond" | "soft" | "acquaintance" | "" => "friend",
                "rival" => "rival",
                "enmity" | "enemy" | "grudge" => "enmity",
                _ => return,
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
                    "deed": deed,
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

/// Reads the per-realm reward budget scalar from `events_budgets.json` (with live v1 defaults).
#[must_use]
pub fn realm_budget_value(budgets: &EventsBudgetsDef, realm_index: i64, key: &str) -> f64 {
    let slug = realm_index_to_slug(realm_index);
    let r_num = realm_index.clamp(0, 4).to_string();
    let rmap = budgets
        .per_realm
        .get(&slug.to_owned())
        .or_else(|| budgets.per_realm.get(&r_num));
    let lookup_key = match key {
        "tu_vi" | "tu_vi_budget" => "tu_vi_pct_max",
        "linh_thach" | "lt_budget" => "linh_thach_max",
        other => other,
    };
    if let Some(m) = rmap {
        for cand in [key, lookup_key] {
            if let Some(val) = m.get(&cand.to_owned()).and_then(|v| v.as_f64())
                && val >= 0.0
            {
                return val;
            }
        }
    }
    match lookup_key {
        "linh_thach_max" => match realm_index.clamp(0, 4) {
            0 => 80.0,
            1 => 600.0,
            2 => 5_000.0,
            3 => 40_000.0,
            _ => 300_000.0,
        },
        "linh_thach_loss_max" => match realm_index.clamp(0, 4) {
            0 => 40.0,
            1 => 300.0,
            2 => 2_500.0,
            3 => 20_000.0,
            _ => 150_000.0,
        },
        "tu_vi_pct_max" => match realm_index.clamp(0, 4) {
            0 => 0.50,
            1 => 0.40,
            2 => 0.30,
            3 => 0.25,
            _ => 0.20,
        },
        _ => 0.0,
    }
}

/// Parses either canonical `"l<N>"` or legacy `"pl<N>"` place ID strings into a [`sim_core::PlaceId`].
#[must_use]
pub fn parse_place_id_any(raw: &str) -> Option<sim_core::PlaceId> {
    let trimmed = raw.trim();
    let digits = trimmed
        .strip_prefix("pl")
        .or_else(|| trimmed.strip_prefix('l'))?;
    let n: u32 = digits.parse().ok()?;
    sim_core::PlaceId::from_u32(n)
}

/// Maps an authored sect rank (e.g. `"chan_truyen"`, `"chap_su"`, `"thai_thuong"`) onto the
/// canonical gameplay `sect_rank` ladder via `world_generation.json:continent.authored_rank`
/// (with live v1 fallback table when `world_generation` is absent).
#[must_use]
pub fn map_authored_rank(raw_rank: &str) -> String {
    let norm = raw_rank.trim();
    if norm.is_empty() {
        return String::new();
    }
    let cached = story_data();
    if let Some(mapped) = cached
        .facts
        .rules
        .world_generation
        .sections
        .get("continent")
        .and_then(|c| c.get("authored_rank"))
        .and_then(|m| m.get(norm))
        .and_then(sim_data::DataVal::as_str)
        .filter(|s| !s.is_empty())
    {
        return mapped.to_owned();
    }
    match norm.to_ascii_lowercase().as_str() {
        "tong_chu" | "founder" | "last_head" => "tong_chu".to_owned(),
        "truong_lao" | "khach_khanh" | "thai_thuong" | "retired_head" | "elder" | "war_marshal"
        | "former_officer" => "truong_lao".to_owned(),
        "noi_mon" | "chap_su" | "chan_truyen" => "noi_mon".to_owned(),
        "ngoai_mon" | "tap_dich" => "ngoai_mon".to_owned(),
        _ => norm.to_owned(),
    }
}

/// Returns `true` if `p` has a past-tie record (`past_spouses`, `past_su_do`, or
/// `extras["past_ket_nghia"]`) referencing `other_s` (mirrors `sim-world::ties::ties_pin::has_past_tie`).
#[must_use]
pub(crate) fn has_past_tie_with(p: &sim_data::PersonRecord, other_s: &str) -> bool {
    let matches_id = |e: &serde_json::Value| {
        e.as_str() == Some(other_s)
            || e.get("id").and_then(serde_json::Value::as_str) == Some(other_s)
            || e.get("master_id").and_then(serde_json::Value::as_str) == Some(other_s)
            || e.get("other_id").and_then(serde_json::Value::as_str) == Some(other_s)
    };
    p.past_spouses.iter().any(matches_id)
        || p.past_su_do.iter().any(matches_id)
        || p.extras
            .get("past_ket_nghia")
            .and_then(serde_json::Value::as_array)
            .is_some_and(|arr| arr.iter().any(matches_id))
}
