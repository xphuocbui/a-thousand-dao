//! Pure stateless headless `ProseComposer` matching `src/gameplay/world/prose_composer.gd`.
//!
//! Zero external RNG draws: every clause pick derives strictly from
//! `GodotPcg32::keyed_str("prose:{event_id}:{comp_id}:{slot_name}").randi_range(0, count - 1)`
//! (exact FNV-1a parity with `RngUtils.keyed_index`).

use sim_core::{GodotPcg32, OrdMap};
use sim_data::{DataVal, L10nOverlay};

use super::prose_tables::{
    COMBAT_AFTERMATH_MARTIAL_CODA_INDICES, COMBAT_DUEL_COMP_IDS,
    DRAWN_WAR_EXCLUDED_MARTIAL_CODA_LEADS, HEALING_PILL_MARTIAL_CODA_IDX,
    IMPERSONAL_MACRO_COMP_IDS, MEMORY_EXCLUDED_GENERAL_OPENINGS, NON_DUEL_GUARDED_CODA_INDICES,
    NON_DUEL_GUARDED_CODA_LEAD_INDICES, PERSONAL_BOND_OR_DUEL_COMP_IDS,
    PERSONAL_EXCLUDED_LOC_INLINE_INDICES, PERSONAL_EXCLUDED_LOC_LEAD_INDICES,
    PERSONAL_EXCLUDED_SECT_INLINE_INDICES, SCORCHED_EARTH_MARTIAL_CODA_IDX,
    SECT_ELDERS_INLINE_INDICES, SECT_ELDERS_LEAD_INDICES, VI_DYNAMIC_PLACE_SUFFIXES,
    is_drawn_war_outcome,
};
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
    /// True when the beat is a ruin delve, pilgrimage, or seclusion (excludes elder sect wrappers).
    pub exclude_sect_elders: bool,
    /// True when the event is lethal (`slots["lethal"] == "true"` or lethal outcome/comp).
    pub lethal: bool,
    /// Optional `winner_sect_id` slot from `war_ended` (empty string means drawn war, non-empty means decisive win).
    pub winner_sect_id: Option<String>,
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

fn is_violent_beat(ctx: &ProseFilterContext) -> bool {
    is_violent_comp(&ctx.comp_id)
        || (ctx.comp_id == "war_ended" && ctx.outcome != "truce")
        || (ctx.comp_id == "great_power_shift"
            && matches!(ctx.kind.as_str(), "sect_shattered" | "sect_fall"))
        || (ctx.comp_id == "memory_entry"
            && matches!(
                ctx.kind.as_str(),
                "death_duel" | "great_war" | "betrayal" | "duel_win" | "duel_loss" | "duel_defeat"
            ))
        || (ctx.comp_id == "sect_succession"
            && matches!(
                ctx.kind.as_str(),
                "violent" | "coup" | "duel" | "rebellion" | "revolt" | "slain" | "combat" | "war"
            ))
        || ctx.lethal
        || matches!(
            ctx.outcome.as_str(),
            "lethal" | "actor_died" | "death" | "slain"
        )
}

/// Returns the allowed original indices for `slot_name` after applying all exclusion banks.
///
/// Falls back to the full `0..pool_len` range only if filtering would leave zero elements.
#[must_use]
pub fn allowed_indices(pool_len: usize, slot_name: &str, ctx: &ProseFilterContext) -> Vec<usize> {
    let mut excluded: Vec<usize> = Vec::new();
    match slot_name {
        "open" | "general_open" => {
            if ctx.comp_id == "memory_entry" {
                extend_unique(&mut excluded, MEMORY_EXCLUDED_GENERAL_OPENINGS);
            }
            if ctx.sky_scene {
                extend_unique(&mut excluded, SKY_GENERAL_OPENING_INDICES);
            }
            if is_violent_beat(ctx) {
                extend_unique(&mut excluded, CALM_LULL_GENERAL_OPENING_INDICES);
            }
            if ctx.impersonal_macro {
                extend_unique(&mut excluded, PERSONAL_ONLY_GENERAL_OPENING_INDICES);
            }
            if ctx.inland_scene {
                extend_unique(&mut excluded, WATER_GENERAL_OPENING_INDICES);
            }
        }
        "craft_open" => {
            if ctx.is_alchemy {
                extend_unique(&mut excluded, NON_ALCHEMY_CRAFT_OPENING_INDICES);
            }
        }
        "loc_inline" => {
            if ctx.sky_scene {
                extend_unique(&mut excluded, SKY_LOC_INLINE_INDICES);
            }
            if PERSONAL_BOND_OR_DUEL_COMP_IDS.contains(&ctx.comp_id.as_str()) {
                extend_unique(&mut excluded, PERSONAL_EXCLUDED_LOC_INLINE_INDICES);
            }
        }
        "loc_lead" => {
            if PERSONAL_BOND_OR_DUEL_COMP_IDS.contains(&ctx.comp_id.as_str()) {
                extend_unique(&mut excluded, PERSONAL_EXCLUDED_LOC_LEAD_INDICES);
            }
        }
        "sect_inline" => {
            if PERSONAL_BOND_OR_DUEL_COMP_IDS.contains(&ctx.comp_id.as_str()) {
                extend_unique(&mut excluded, PERSONAL_EXCLUDED_SECT_INLINE_INDICES);
            }
            if ctx.exclude_sect_elders {
                extend_unique(&mut excluded, SECT_ELDERS_INLINE_INDICES);
            }
        }
        "sect_lead" => {
            if ctx.exclude_sect_elders {
                extend_unique(&mut excluded, SECT_ELDERS_LEAD_INDICES);
            }
        }
        "somber_coda" => {
            if ctx.is_mourning {
                extend_unique(&mut excluded, NON_MOURNING_SOMBER_CODA_INDICES);
            }
            let is_lethal = ctx.lethal
                || matches!(
                    ctx.outcome.as_str(),
                    "lethal" | "actor_died" | "death" | "slain"
                )
                || matches!(ctx.comp_id.as_str(), "duel_lethal" | "tick_duel_kill");
            let is_non_lethal_non_death = !is_lethal
                && !ctx.is_mourning
                && !(ctx.comp_id == "memory_entry"
                    && matches!(
                        ctx.kind.as_str(),
                        "death" | "death_duel" | "kin_slain" | "master_slain" | "disciple_slain"
                    ));
            if ctx.non_personal_ruin_or_fall || is_non_lethal_non_death {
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
            if is_drawn_war_outcome(&ctx.comp_id, &ctx.outcome, ctx.winner_sect_id.as_deref()) {
                extend_unique(&mut excluded, DRAWN_WAR_EXCLUDED_MARTIAL_CODAS);
            }
            if pool_len > 2 {
                let is_lethal = ctx.lethal
                    || matches!(
                        ctx.outcome.as_str(),
                        "lethal" | "actor_died" | "death" | "slain"
                    );
                let allow_battle = matches!(
                    ctx.comp_id.as_str(),
                    "war_declared" | "sect_shattered" | "ruin_formed"
                ) || (matches!(
                    ctx.comp_id.as_str(),
                    "coloc_duel" | "duel_lethal" | "tick_duel_kill"
                ) && (is_lethal
                    || matches!(ctx.comp_id.as_str(), "duel_lethal" | "tick_duel_kill")));
                if !allow_battle {
                    extend_unique(
                        &mut excluded,
                        &[
                            SCORCHED_EARTH_MARTIAL_CODA_IDX,
                            HEALING_PILL_MARTIAL_CODA_IDX,
                        ],
                    );
                }
                let allow_aftermath = !matches!(
                    ctx.comp_id.as_str(),
                    "artifact_chronicle" | "coloc_betrayal" | "betrayal"
                );
                if !allow_aftermath {
                    extend_unique(&mut excluded, COMBAT_AFTERMATH_MARTIAL_CODA_INDICES);
                }
            }
        }
        "martial_coda_lead" => {
            if is_drawn_war_outcome(&ctx.comp_id, &ctx.outcome, ctx.winner_sect_id.as_deref()) {
                extend_unique(&mut excluded, DRAWN_WAR_EXCLUDED_MARTIAL_CODA_LEADS);
            }
        }
        "guarded_coda" => {
            if COMBAT_DUEL_COMP_IDS.contains(&ctx.comp_id.as_str()) {
                extend_unique(&mut excluded, NON_DUEL_GUARDED_CODA_INDICES);
            }
        }
        "guarded_coda_lead" => {
            if COMBAT_DUEL_COMP_IDS.contains(&ctx.comp_id.as_str()) {
                extend_unique(&mut excluded, NON_DUEL_GUARDED_CODA_LEAD_INDICES);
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

/// Renders one event using deterministic FNV-1a template picking over the live `prose_composer`
/// overlay banks (themes, moods, frames, place and sect phrases), exclusion banks,
/// single-pass `{token}` substitution, and optional Formula F3 `en_PSEUDO` transform.
#[must_use]
pub fn render_event(
    event_id: &str,
    comp_id: &str,
    slots: &OrdMap<String, String>,
    locale: &str,
    overlay: Option<&L10nOverlay>,
) -> String {
    render_event_with_peer(event_id, comp_id, slots, locale, overlay, None)
}

/// Like [`render_event`], accepting an optional peer-locale overlay (typically `en` when
/// rendering `vi`, or `vi` when rendering `en`) so fronted-clause stripping, redundant-ruin
/// filtering, and participle-leaving coda filtering stay 100% index-symmetric across locales
/// (`RC2A-P2-05`, `prose_composer.gd:1197, 1595`).
#[must_use]
pub fn render_event_with_peer(
    event_id: &str,
    comp_id: &str,
    slots: &OrdMap<String, String>,
    locale: &str,
    overlay: Option<&L10nOverlay>,
    peer_overlay: Option<&L10nOverlay>,
) -> String {
    render_event_with_peer_slots(
        event_id,
        comp_id,
        slots,
        locale,
        overlay,
        peer_overlay,
        None,
    )
}

/// Like [`render_event_with_peer`], also accepting peer-locale entity slots so `item_embeds_loc`
/// (`prose_composer.gd:1656-1668`) suppresses place/sect wrapping symmetrically across EN and VI.
#[must_use]
pub fn render_event_with_peer_slots(
    event_id: &str,
    comp_id: &str,
    slots: &OrdMap<String, String>,
    locale: &str,
    overlay: Option<&L10nOverlay>,
    peer_overlay: Option<&L10nOverlay>,
    peer_slots: Option<&OrdMap<String, String>>,
) -> String {
    let loc_trimmed = locale.trim();
    let is_pseudo = loc_trimmed == PSEUDO_LOCALE;
    let is_en = loc_trimmed.to_ascii_lowercase().starts_with("en")
        || is_pseudo
        || overlay.is_some_and(|ov| ov.resolved == sim_data::Locale::En);
    let raw_kind = slots.get("kind").map(String::as_str).unwrap_or("");
    let mem_kind = slots.get("mem_kind").map(String::as_str).unwrap_or("");
    let kind = if comp_id == "memory_entry" && !mem_kind.is_empty() {
        mem_kind
    } else {
        raw_kind
    };
    let outcome = slots.get("outcome").map(String::as_str).unwrap_or("");
    let is_mourn_tok = |k: &str| {
        matches!(
            k,
            "bereavement"
                | "kin_slain"
                | "master_slain"
                | "disciple_slain"
                | "spouse_died"
                | "widowed"
        )
    };
    let actor = slots
        .get("actor")
        .filter(|s| !s.trim().is_empty())
        .or_else(|| slots.get("actor_name"))
        .map(String::as_str)
        .unwrap_or("");
    let lethal = super::prose_core_select::slot_truthy(slots, "lethal")
        || matches!(outcome, "lethal" | "actor_died" | "death" | "slain")
        || matches!(comp_id, "duel_lethal" | "tick_duel_kill");
    let ctx = ProseFilterContext {
        comp_id: comp_id.to_owned(),
        kind: kind.to_owned(),
        outcome: outcome.to_owned(),
        sky_scene: outcome == "holy_pilgrimage"
            || kind == "pilgrimage_holy_peak"
            || mem_kind == "holy_pilgrimage",
        inland_scene: kind.contains("gate") || kind.contains("mountain") || kind.contains("abode"),
        impersonal_macro: IMPERSONAL_MACRO_COMP_IDS.contains(&comp_id)
            || (comp_id == "sect_succession"
                && super::prose_core_select::normalize_succession_kind(kind, outcome, actor)
                    == "vacant"),
        is_mourning: comp_id == "tie_end"
            || (comp_id == "memory_entry" && is_mourn_tok(mem_kind))
            || (comp_id != "memory_entry" && is_mourn_tok(raw_kind)),
        non_personal_ruin_or_fall: matches!(
            comp_id,
            "ruin_formed" | "ruin_deepened" | "sect_shattered" | "sect_schism"
        ) || (comp_id == "great_power_shift"
            && matches!(
                raw_kind,
                "sect_shattered" | "sect_fall" | "sect_dissolution"
            )),
        is_alchemy: {
            let is_alch = |s: &str| {
                matches!(
                    s,
                    "alchemy_grand_concoction"
                        | "grand_concoction"
                        | "cauldron_ruined"
                        | "alchemy_setback"
                ) || s.contains("alchemy")
                    || s.contains("concoction")
            };
            is_alch(kind) || is_alch(outcome) || is_alch(mem_kind)
        },
        non_fatal_betrayal: !lethal
            && (matches!(comp_id, "betrayal" | "coloc_betrayal")
                || (comp_id == "memory_entry"
                    && matches!(mem_kind, "betrayal" | "mentor_betrayal"))),
        exclude_sect_elders: matches!(comp_id, "ruin_formed" | "ruin_deepened")
            || (matches!(
                comp_id,
                "milestone_intent" | "milestone_outcome" | "milestone_complete"
            ) && (matches!(
                kind,
                "ruin_pilgrimage"
                    | "pilgrimage_holy_peak"
                    | "holy_pilgrimage"
                    | "seclusion_trial"
                    | "seclusion_insight"
                    | "seclusion_breakthrough"
            ) || matches!(
                outcome,
                "ruin_pilgrimage"
                    | "pilgrimage_holy_peak"
                    | "holy_pilgrimage"
                    | "seclusion_insight"
                    | "seclusion_breakthrough"
                    | "enlightened"
            )))
            || (comp_id == "memory_entry"
                && matches!(
                    mem_kind,
                    "ruin_pilgrimage"
                        | "pilgrimage_holy_peak"
                        | "holy_pilgrimage"
                        | "seclusion_trial"
                        | "seclusion_insight"
                        | "seclusion_breakthrough"
                        | "enlightened"
                        | "pilgrimage_insight"
                )),
        lethal,
        winner_sect_id: slots.get("winner_sect_id").cloned(),
    };

    let mut resolved_slots = slots.clone();
    if resolved_slots
        .get("actor")
        .is_none_or(|s| s.trim().is_empty())
        && !actor.trim().is_empty()
    {
        resolved_slots.insert("actor".to_owned(), actor.to_owned());
    }
    if is_en && let Some(place) = resolved_slots.get("place").cloned() {
        resolved_slots.insert(
            "place".to_owned(),
            localize_dynamic_place_name(&place, true),
        );
    }

    let peer_resolved = peer_slots.map(|ps| {
        let mut p = ps.clone();
        if peer_overlay.is_some_and(|po| po.resolved == sim_data::Locale::En)
            && let Some(place) = p.get("place").cloned()
        {
            p.insert(
                "place".to_owned(),
                localize_dynamic_place_name(&place, true),
            );
        }
        p
    });

    let template = overlay.and_then(|ov| {
        super::prose_overlay::assemble(
            ov,
            peer_overlay,
            event_id,
            comp_id,
            &ctx,
            &resolved_slots,
            peer_resolved.as_ref(),
        )
    });
    match template {
        Some(tpl) => {
            if let Some(ov) = overlay {
                super::prose_overlay::fill_default_slots(
                    ov,
                    comp_id,
                    &ctx,
                    &tpl,
                    &mut resolved_slots,
                );
            }
            let tpl = if is_pseudo {
                pseudo_transform(&tpl, DEFAULT_PSEUDO_EXPANSION_PCT)
            } else {
                tpl
            };
            let text = substitute_tokens(&tpl, &resolved_slots);
            super::prose_overlay::sanitize(&text, is_pseudo)
        }
        None => {
            let core = resolved_slots
                .get("core")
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

/// Normalizes Vietnamese text to trimmed NFC lowercase for matching against NFC probe literals.
pub(super) fn normalize_vi_probe(s: &str) -> String {
    sim_core::text_norm::to_nfc(s.trim()).to_lowercase()
}

/// Translates dynamic Vietnamese ruin/abode/remnant place names into English when `is_en` is true.
#[must_use]
pub fn localize_dynamic_place_name(raw_name: &str, is_en: bool) -> String {
    let trimmed = raw_name.trim();
    if !is_en || trimmed.is_empty() {
        return raw_name.to_owned();
    }
    let nfc = sim_core::text_norm::to_nfc(trimmed);
    let low = nfc.to_lowercase();
    for &(vi_pref, en_pref) in VI_DYNAMIC_PLACE_PREFIXES {
        if low.starts_with(vi_pref) {
            let rest = nfc
                .chars()
                .skip(vi_pref.chars().count())
                .collect::<String>();
            let suffix = rest.trim();
            if !suffix.is_empty() {
                return format!("{en_pref}{suffix}");
            }
        }
    }
    for &(vi_suf, en_suf) in VI_DYNAMIC_PLACE_SUFFIXES {
        if low.ends_with(vi_suf) {
            let keep_len = nfc.chars().count().saturating_sub(vi_suf.chars().count());
            let head: String = nfc.chars().take(keep_len).collect();
            let head = head.trim();
            if !head.is_empty() {
                return format!("{head}{en_suf}");
            }
        }
    }
    raw_name.to_owned()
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
