//! Pure stateless headless `ProseComposer` matching `src/gameplay/world/prose_composer.gd`.
//!
//! Zero external RNG draws: every clause pick derives strictly from
//! `GodotPcg32::keyed_str("prose:{event_id}:{comp_id}:{slot_name}").randi_range(0, count - 1)`
//! (exact FNV-1a parity with `RngUtils.keyed_index`).

use sim_core::{GodotPcg32, OrdMap};
use sim_data::{DataVal, L10nOverlay};

use super::tier2::{
    DEFAULT_PSEUDO_EXPANSION_PCT, PSEUDO_LOCALE, pseudo_transform, substitute_tokens,
};

/// Memory/milestone kinds that must NEVER receive bereavement/mourning codas.
pub const NON_BEREAVEMENT_KINDS: &[&str] = &[
    "tribulation_scar",
    "tribulation_breakthrough",
    "realm_breakthrough",
    "breakthrough",
    "seclusion_insight",
    "seclusion_breakthrough",
    "seclusion_trial",
    "enlightened",
    "holy_pilgrimage",
    "pilgrimage_holy_peak",
    "grand_concoction",
    "alchemy_grand_concoction",
    "forged_art",
    "forged_relic",
    "took_protege",
    "founded_clan",
    "prestige_gain",
];

/// Sky-framed general opening indices excluded on sky/holy-peak cores.
pub const SKY_GENERAL_OPENING_INDICES: &[usize] = &[0, 12];
/// Calm/lull general opening indices excluded on violent clashes.
pub const CALM_LULL_GENERAL_OPENING_INDICES: &[usize] = &[11, 32, 39];
/// Non-alchemy craft opening indices excluded on alchemy concoctions.
pub const NON_ALCHEMY_CRAFT_OPENING_INDICES: &[usize] = &[3, 6, 11];
/// Somber coda indices excluded on mourning/bereavement events (wrong subject or carnage).
pub const NON_MOURNING_SOMBER_CODA_INDICES: &[usize] = &[2, 3, 5, 8, 11, 13, 15, 18, 19];
/// Personal-mortality / pill somber codas excluded from place ruins and sect falls.
pub const PERSONAL_MORTALITY_SOMBER_CODA_INDICES: &[usize] = &[11, 17];
/// Non-mourning somber coda lead indices.
pub const NON_MOURNING_SOMBER_CODA_LEAD_INDICES: &[usize] = &[13];
/// Personal-only general opening indices excluded on impersonal macro/war events.
pub const PERSONAL_ONLY_GENERAL_OPENING_INDICES: &[usize] = &[5];
/// Water/harbor general opening indices excluded from interior/mountain-gate scenes.
pub const WATER_GENERAL_OPENING_INDICES: &[usize] = &[28, 40, 44];
/// Sky-framed inline location indices excluded on sky/holy-peak scenes.
pub const SKY_LOC_INLINE_INDICES: &[usize] = &[7];
/// Non-fatal betrayal excluded somber codas.
pub const NON_FATAL_BETRAYAL_EXCLUDED_SOMBER_CODAS: &[usize] = &[2, 3, 5, 11, 15, 17, 18];
/// Drawn/stalemate/truce war excluded martial codas.
pub const DRAWN_WAR_EXCLUDED_MARTIAL_CODAS: &[usize] = &[2, 4, 6, 8, 23, 26, 31, 33];

/// Public-rumor crowd frame bank excluded on private personal events.
pub const PRIVATE_EVENT_COMP_IDS: &[&str] = &[
    "memory_entry",
    "coloc_bond",
    "bond_formed",
    "milestone_intent",
    "milestone_outcome",
    "milestone_complete",
    "trait_shift",
    "trait_drift",
    "lineage_founded",
    "npc_event",
    "arc_stage",
    "tie_end",
];

/// Violent composition IDs excluding calm/lull openings.
pub const VIOLENT_COMP_IDS: &[&str] = &[
    "war_declared",
    "sect_war",
    "sect_war_battle",
    "sect_shattered",
    "duel_lethal",
    "coloc_duel",
    "duel_win",
    "tick_duel_kill",
    "coloc_betrayal",
    "betrayal",
    "ht_fallen",
];

/// Drawn/truce/stalemate war outcome tokens.
pub const DRAWN_WAR_OUTCOMES: &[&str] = &[
    "truce",
    "forced_truce",
    "treaty",
    "armistice",
    "peace",
    "pact",
    "draw",
    "stalemate",
    "exhaustion",
    "inconclusive",
    "withdrawn",
    "dissolved",
    "default",
    "",
];

/// Dynamic Vietnamese ruin/abode/remnant prefixes translated cleanly in English.
const VI_DYNAMIC_PLACE_PREFIXES: &[(&str, &str)] = &[
    ("phế động phủ của ", "Ruined Abode of "),
    ("phế động phủ ở ", "Ruined Abode in "),
    ("phế động phủ ", "Ruined Abode of "),
    ("động phủ cũ của ", "Former Abode of "),
    ("động phủ của ", "Cave Abode of "),
    ("động phủ ở ", "Cave Abode in "),
    ("động phủ ", "Cave Abode of "),
    ("di tích cổ của ", "Ancient Ruins of "),
    ("di tích cổ ở ", "Ancient Ruins in "),
    ("di tích cổ ", "Ancient Ruins of "),
    ("di tích của ", "Ruins of "),
    ("di tích ở ", "Ruins in "),
    ("di tích ", "Ruins of "),
    ("phế tích của ", "Ruins of "),
    ("phế tích ở ", "Ruins in "),
    ("phế tích ", "Ruins of "),
    ("tàn tích của ", "Ruins of "),
    ("tàn tích ở ", "Ruins in "),
    ("tàn tích ", "Ruins of "),
    ("di chỉ của ", "Ruins of "),
    ("di chỉ ở ", "Ruins in "),
    ("di chỉ ", "Ruins of "),
    ("cố địa của ", "Former Grounds of "),
    ("cố địa ở ", "Former Grounds in "),
    ("cố địa ", "Former Grounds of "),
    ("bí cảnh của ", "Secret Realm of "),
    ("bí cảnh ở ", "Secret Realm in "),
    ("bí cảnh ", "Secret Realm of "),
    ("phúc địa của ", "Blessed Land of "),
    ("phúc địa ở ", "Blessed Land in "),
    ("phúc địa ", "Blessed Land of "),
];

/// Context controlling deterministic exclusion-bank filtering.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct ProseFilterContext {
    /// Composition ID (e.g. `"memory_entry"`, `"sect_war"`).
    pub comp_id: String,
    /// Specific memory/milestone/event kind (e.g. `"holy_pilgrimage"`).
    pub kind: String,
    /// Event outcome token (e.g. `"truce"`, `"lethal"`).
    pub outcome: String,
    /// True when the scene core is sky/holy-peak framed.
    pub sky_scene: bool,
    /// True when the scene is mountain-gate/interior (excludes harbor/water openings).
    pub inland_scene: bool,
    /// True when the event is an impersonal macro/war event.
    pub impersonal_macro: bool,
    /// True when the event is a mourning/bereavement entry.
    pub is_mourning: bool,
    /// True when the event is a non-personal ruin/sect-fall event.
    pub non_personal_ruin_or_fall: bool,
    /// True when the event is an alchemy concoction.
    pub is_alchemy: bool,
    /// True when the event is a non-fatal betrayal.
    pub non_fatal_betrayal: bool,
}

/// Slot-selection result preserving the original pool index prior to filtering.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PickedClause {
    /// Original index inside the unfiltered clause bank.
    pub orig_idx: usize,
    /// Selected clause text.
    pub text: String,
}

/// Exact FNV-1a keyed index matching `RngUtils.keyed_index(key, count)`.
///
/// Returns `None` when `count == 0`.
#[must_use]
pub fn keyed_index(key: &str, count: usize) -> Option<usize> {
    if count == 0 {
        return None;
    }
    let idx = GodotPcg32::keyed_str(key).randi_range(0, (count - 1) as i32);
    if idx < 0 || (idx as usize) >= count {
        Some(0)
    } else {
        Some(idx as usize)
    }
}

/// Returns `true` when `comp_id` is a private personal event (must exclude crowd rumor frames).
#[must_use]
pub fn is_private_event(comp_id: &str) -> bool {
    PRIVATE_EVENT_COMP_IDS.contains(&comp_id)
}

/// Returns `true` when `kind` must never receive bereavement/mourning codas.
#[must_use]
pub fn is_non_bereavement_kind(kind: &str) -> bool {
    NON_BEREAVEMENT_KINDS.contains(&kind)
}

/// Returns `true` when `comp_id` is a violent clash event (must exclude calm/lull openings).
#[must_use]
pub fn is_violent_comp(comp_id: &str) -> bool {
    VIOLENT_COMP_IDS.contains(&comp_id)
}

/// Returns the allowed original indices for `slot_name` after applying all exclusion banks.
///
/// Falls back to the full `0..pool_len` range only if filtering would leave zero elements.
#[must_use]
pub fn allowed_indices(pool_len: usize, slot_name: &str, ctx: &ProseFilterContext) -> Vec<usize> {
    let mut excluded: Vec<usize> = Vec::new();
    match slot_name {
        "open" | "general_open" => {
            if ctx.sky_scene {
                extend_unique(&mut excluded, SKY_GENERAL_OPENING_INDICES);
            }
            if is_violent_comp(&ctx.comp_id) {
                extend_unique(&mut excluded, CALM_LULL_GENERAL_OPENING_INDICES);
            }
            if ctx.is_alchemy {
                extend_unique(&mut excluded, NON_ALCHEMY_CRAFT_OPENING_INDICES);
            }
            if ctx.impersonal_macro {
                extend_unique(&mut excluded, PERSONAL_ONLY_GENERAL_OPENING_INDICES);
            }
            if ctx.inland_scene {
                extend_unique(&mut excluded, WATER_GENERAL_OPENING_INDICES);
            }
        }
        "loc_inline" => {
            if ctx.sky_scene {
                extend_unique(&mut excluded, SKY_LOC_INLINE_INDICES);
            }
        }
        "somber_coda" => {
            if ctx.is_mourning {
                extend_unique(&mut excluded, NON_MOURNING_SOMBER_CODA_INDICES);
            }
            if ctx.non_personal_ruin_or_fall {
                extend_unique(&mut excluded, PERSONAL_MORTALITY_SOMBER_CODA_INDICES);
            }
            if ctx.non_fatal_betrayal {
                extend_unique(&mut excluded, NON_FATAL_BETRAYAL_EXCLUDED_SOMBER_CODAS);
            }
        }
        "somber_coda_lead" => {
            if ctx.is_mourning {
                extend_unique(&mut excluded, NON_MOURNING_SOMBER_CODA_LEAD_INDICES);
            }
        }
        "martial_coda" => {
            if DRAWN_WAR_OUTCOMES.contains(&ctx.outcome.as_str()) {
                extend_unique(&mut excluded, DRAWN_WAR_EXCLUDED_MARTIAL_CODAS);
            }
        }
        "frame" | "public_frame" => {
            // Callers supply dedicated non-crowd frames for private events;
            // handled at pool selection level via `is_private_event`.
        }
        _ => {}
    }

    let kept: Vec<usize> = (0..pool_len).filter(|i| !excluded.contains(i)).collect();
    if kept.is_empty() {
        (0..pool_len).collect()
    } else {
        kept
    }
}

/// Deterministically picks one clause from `pool` after exclusion-bank filtering.
#[must_use]
pub fn pick_clause(
    pool: &[String],
    event_id: &str,
    comp_id: &str,
    slot_name: &str,
    ctx: &ProseFilterContext,
) -> Option<PickedClause> {
    if pool.is_empty() {
        return None;
    }
    let indices = allowed_indices(pool.len(), slot_name, ctx);
    let key = format!("prose:{event_id}:{comp_id}:{slot_name}");
    let pick_pos = keyed_index(&key, indices.len())?;
    let orig_idx = indices[pick_pos];
    Some(PickedClause {
        orig_idx,
        text: pool[orig_idx].trim().to_owned(),
    })
}

/// Renders one event using deterministic FNV-1a template picking, exclusion banks,
/// single-pass `{token}` substitution, and optional Formula F3 `en_PSEUDO` transform.
#[must_use]
pub fn render_event(
    event_id: &str,
    comp_id: &str,
    slots: &OrdMap<String, String>,
    locale: &str,
    overlay: Option<&L10nOverlay>,
) -> String {
    let is_pseudo = locale == PSEUDO_LOCALE;
    let is_en = locale == "en" || is_pseudo;
    let kind = slots
        .get(&"kind".to_owned())
        .map(String::as_str)
        .unwrap_or("");
    let outcome = slots
        .get(&"outcome".to_owned())
        .map(String::as_str)
        .unwrap_or("");
    let ctx = ProseFilterContext {
        comp_id: comp_id.to_owned(),
        kind: kind.to_owned(),
        outcome: outcome.to_owned(),
        sky_scene: kind.contains("holy") || kind.contains("sky") || kind.contains("pilgrimage"),
        inland_scene: kind.contains("gate") || kind.contains("mountain") || kind.contains("abode"),
        impersonal_macro: comp_id.starts_with("war_") || comp_id.starts_with("sect_"),
        is_mourning: matches!(
            kind,
            "bereavement"
                | "kin_slain"
                | "master_slain"
                | "disciple_slain"
                | "spouse_died"
                | "widowed"
        ),
        non_personal_ruin_or_fall: matches!(comp_id, "sect_fall" | "sect_shattered" | "place_ruin"),
        is_alchemy: kind.contains("alchemy") || kind.contains("concoction"),
        non_fatal_betrayal: (comp_id == "betrayal" || comp_id == "coloc_betrayal")
            && !matches!(outcome, "lethal" | "actor_died" | "death" | "slain"),
    };

    let mut resolved_slots = slots.clone();
    if is_en && let Some(place) = resolved_slots.get(&"place".to_owned()).cloned() {
        resolved_slots.insert(
            "place".to_owned(),
            localize_dynamic_place_name(&place, true),
        );
    }

    let template = if let Some(ov) = overlay {
        pick_overlay_template(ov, event_id, comp_id, &ctx)
    } else {
        None
    };

    match template {
        Some(tpl) => {
            let mut merged = resolved_slots;
            if let Some(ov) = overlay {
                fill_overlay_clauses(ov, event_id, comp_id, &ctx, &mut merged);
            }
            if is_non_bereavement_kind(&ctx.kind) {
                merged.shift_remove(&"somber_coda".to_owned());
            }
            let base_tpl = if is_pseudo {
                pseudo_transform(&tpl, DEFAULT_PSEUDO_EXPANSION_PCT)
            } else {
                tpl
            };
            substitute_tokens(&base_tpl, &merged)
        }
        None => {
            let core = resolved_slots
                .get(&"core".to_owned())
                .cloned()
                .unwrap_or_else(|| format!("[{comp_id}]"));
            let out = substitute_tokens(&core, &resolved_slots);
            if is_pseudo {
                pseudo_transform(&out, DEFAULT_PSEUDO_EXPANSION_PCT)
            } else {
                out
            }
        }
    }
}

/// Translates dynamic Vietnamese ruin/abode/remnant place names into English when `is_en` is true.
#[must_use]
pub fn localize_dynamic_place_name(raw_name: &str, is_en: bool) -> String {
    let trimmed = raw_name.trim();
    if !is_en || trimmed.is_empty() {
        return raw_name.to_owned();
    }
    let low = trimmed.to_lowercase();
    for &(vi_pref, en_pref) in VI_DYNAMIC_PLACE_PREFIXES {
        if low.starts_with(vi_pref) {
            let rest = trimmed
                .chars()
                .skip(vi_pref.chars().count())
                .collect::<String>();
            let suffix = rest.trim();
            if !suffix.is_empty() {
                return format!("{en_pref}{suffix}");
            }
        }
    }
    raw_name.to_owned()
}

fn pick_overlay_template(
    ov: &L10nOverlay,
    event_id: &str,
    comp_id: &str,
    ctx: &ProseFilterContext,
) -> Option<String> {
    let records = ov.entries.get(&"records".to_owned())?;
    let grammars = records.get("grammars")?;
    let key = if is_private_event(comp_id) {
        "private"
    } else if comp_id.starts_with("war_") || comp_id.starts_with("sect_") {
        "macro"
    } else {
        "base"
    };
    let arr = grammars
        .get(key)
        .or_else(|| grammars.get("base"))
        .and_then(|v| v.as_array())?;
    let pool: Vec<String> = arr
        .iter()
        .filter_map(|v| v.as_str().map(str::to_owned))
        .collect();
    pick_clause(&pool, event_id, comp_id, "grammar", ctx).map(|c| c.text)
}

fn fill_overlay_clauses(
    ov: &L10nOverlay,
    event_id: &str,
    comp_id: &str,
    ctx: &ProseFilterContext,
    slots: &mut OrdMap<String, String>,
) {
    let Some(records) = ov.entries.get(&"records".to_owned()) else {
        return;
    };
    for slot_name in [
        "open",
        "frame",
        "coda",
        "somber_coda",
        "martial_coda",
        "loc_inline",
        "inflect",
    ] {
        if slots.contains_key(&slot_name.to_owned()) {
            continue;
        }
        if slot_name == "frame" && is_private_event(comp_id) {
            continue;
        }
        if slot_name == "somber_coda" && is_non_bereavement_kind(&ctx.kind) {
            continue;
        }
        if let Some(arr) = records.get(slot_name).and_then(|v| v.as_array()) {
            let pool: Vec<String> = arr
                .iter()
                .filter_map(|v| v.as_str().map(str::to_owned))
                .collect();
            if let Some(picked) = pick_clause(&pool, event_id, comp_id, slot_name, ctx) {
                slots.insert(slot_name.to_owned(), picked.text);
            }
        }
    }
}

fn extend_unique(dst: &mut Vec<usize>, src: &[usize]) {
    for &idx in src {
        if !dst.contains(&idx) {
            dst.push(idx);
        }
    }
}

/// Convenience marker struct mirroring GDScript's `ProseComposer`.
#[derive(Debug, Default, Clone, Copy)]
pub struct ProseComposer;

impl ProseComposer {
    /// Delegates to [`render_event`].
    #[must_use]
    pub fn render_event(
        event_id: &str,
        comp_id: &str,
        slots: &OrdMap<String, String>,
        locale: &str,
        overlay: Option<&L10nOverlay>,
    ) -> String {
        render_event(event_id, comp_id, slots, locale, overlay)
    }

    /// Delegates to [`keyed_index`].
    #[must_use]
    pub fn keyed_index(key: &str, count: usize) -> Option<usize> {
        keyed_index(key, count)
    }
}

/// Ensures `DataVal` helper import stays available for future typed prose banks.
#[must_use]
pub fn extract_slot_str(val: &DataVal, key: &str) -> Option<String> {
    val.get(key).and_then(DataVal::as_str).map(str::to_owned)
}
