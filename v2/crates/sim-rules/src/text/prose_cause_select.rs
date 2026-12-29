//! Cause-phrase inference, item/sect/place anchoring, and positive-target fallback
//! ported from `prose_composer.gd:2405-2605, 3160-3200`.

use sim_core::OrdMap;
use sim_data::DataVal;

use super::prose::{ProseFilterContext, keyed_index, pick_clause};
use super::prose_core_select::{normalize_schism_kind, strings};

const CAUSE_ELIGIBLE_COMP_IDS: &[&str] = &[
    "coloc_duel",
    "duel_win",
    "duel_spar",
    "duel_lethal",
    "tick_duel_kill",
    "coloc_betrayal",
    "betrayal",
    "arc_stage",
    "arc_climax",
    "coloc_bond",
    "bond_formed",
    "milestone_intent",
    "milestone_outcome",
    "milestone_complete",
    "war_declared",
    "war_ended",
    "sect_schism",
    "sect_shattered",
    "npc_event",
];

const PEACEFUL_MILESTONE_KINDS: &[&str] = &[
    "seclusion_trial",
    "seclusion_insight",
    "seclusion_breakthrough",
    "enlightened",
    "scarred",
    "alchemy_grand_concoction",
    "grand_concoction",
    "cauldron_ruined",
    "alchemy_setback",
    "pilgrimage_holy_peak",
    "holy_pilgrimage",
    "pilgrimage_repelled",
    "ruin_pilgrimage",
    "pilgrimage_insight",
    "forge_signature_art_or_relic",
    "forged_art",
    "forged_relic",
    "take_protege",
    "took_protege",
    "sought_protege",
    "found_branch_clan",
    "founded_clan",
    "prestige_gain",
];

const POSITIVE_BOND_KINDS: &[&str] = &[
    "bond_formed",
    "dao_lu_bond",
    "sworn_brother",
    "sworn",
    "bonded_ally",
    "dao_companion",
    "dao_lu",
    "ket_nghia",
    "su_do",
    "disciple",
    "mentor",
    "master_disciple",
    "took_protege",
    "sought_protege",
    "saved_life",
    "shared_trial",
    "friend",
    "reconcile",
    "bereavement",
    "widowed",
    "spouse_died",
];

const HOSTILE_TARGET_KINDS: &[&str] = &[
    "betrayal",
    "mentor_betrayal",
    "duel_win",
    "duel_loss",
    "duel_defeat",
    "ambush",
    "rival",
    "enmity",
    "feud",
];

/// True when an empty `{target}` slot should fall back to `"unknown_companion"` rather than
/// hostile `"unknown_target"` (`prose_composer.gd:3171-3199`).
pub(super) fn is_positive_target_event(
    comp_id: &str,
    slots: &OrdMap<String, String>,
    ctx: &ProseFilterContext,
) -> bool {
    let mk = slots
        .get("mem_kind")
        .map(|s| s.trim().to_ascii_lowercase())
        .unwrap_or_default();
    let bk = slots
        .get("bond_kind")
        .or_else(|| slots.get("tie_kind"))
        .or_else(|| slots.get("kind"))
        .map(|s| s.trim().to_ascii_lowercase())
        .unwrap_or_else(|| ctx.kind.trim().to_ascii_lowercase());
    matches!(
        comp_id,
        "coloc_bond" | "bond_formed" | "milestone_take_protege"
    ) || POSITIVE_BOND_KINDS.contains(&mk.as_str())
        || POSITIVE_BOND_KINDS.contains(&bk.as_str())
        || (comp_id == "memory_entry"
            && !HOSTILE_TARGET_KINDS.contains(&mk.as_str())
            && !HOSTILE_TARGET_KINDS.contains(&bk.as_str()))
}

/// Context for [`resolve_cause_phrase`].
pub(super) struct CauseResolveCtx<'a> {
    pub event_id: &'a str,
    pub comp_id: &'a str,
    pub ctx: &'a ProseFilterContext,
    pub slots: &'a OrdMap<String, String>,
    pub core_tpl: &'a str,
    pub use_place_wrap: bool,
    pub use_sect_wrap: bool,
    pub item_embeds_place: bool,
    pub item_embeds_sect: bool,
}

/// Resolves the cause clause (`prose_composer.gd:2405-2605`), honoring explicit `cause` / `cause_key`
/// overrides, item/sect/place anchored cause banks, and `_infer_cause_key`.
pub(super) fn resolve_cause_phrase(records: &DataVal, req: &CauseResolveCtx<'_>) -> String {
    let event_id = req.event_id;
    let comp_id = req.comp_id;
    let ctx = req.ctx;
    let slots = req.slots;
    let core_tpl = req.core_tpl;
    let use_place_wrap = req.use_place_wrap;
    let use_sect_wrap = req.use_sect_wrap;
    let slot = |k: &str| slots.get(k).map(String::as_str).unwrap_or("");
    if !slot("cause").is_empty() {
        return slot("cause").to_owned();
    }
    let explicit_key = slot("cause_key");
    if !explicit_key.is_empty() {
        let pool = strings(
            records
                .get("cause_phrases")
                .and_then(|b| b.get(explicit_key)),
        );
        return pick_clause(&pool, event_id, comp_id, "cause", ctx)
            .map(|c| c.text)
            .unwrap_or_default();
    }
    if !CAUSE_ELIGIBLE_COMP_IDS.contains(&comp_id) {
        return String::new();
    }
    let Some(plain_bank) = records.get("cause_phrases") else {
        return String::new();
    };
    if !slot("item").is_empty()
        && !core_tpl.contains("{item}")
        && matches!(
            comp_id,
            "coloc_duel"
                | "duel_win"
                | "duel_lethal"
                | "tick_duel_kill"
                | "coloc_betrayal"
                | "betrayal"
                | "arc_stage"
                | "arc_climax"
        )
    {
        let item_pool = strings(records.get("cause_phrases_with_item"));
        if !item_pool.is_empty() {
            return pick_clause(&item_pool, event_id, comp_id, "cause_item", ctx)
                .map(|c| c.text)
                .unwrap_or_default();
        }
    }
    let ckey = infer_cause_key(comp_id, ctx, slots);
    if ckey.is_empty() {
        return String::new();
    }
    let core_has_loc_or_sect = core_tpl.contains("{place}")
        || core_tpl.contains("{sect}")
        || core_tpl.contains("{other_sect}");
    let item_embeds_loc = req.item_embeds_place || req.item_embeds_sect;
    let can_anchor_sect = !slot("sect").is_empty()
        && !use_place_wrap
        && !use_sect_wrap
        && !core_has_loc_or_sect
        && !item_embeds_loc;
    let can_anchor_place = !slot("place").is_empty()
        && !use_place_wrap
        && !use_sect_wrap
        && !core_has_loc_or_sect
        && !item_embeds_loc;
    if can_anchor_sect && matches!(ckey, "sect_standing" | "border_claim" | "sect_schism") {
        let sect_pool = strings(records.get("cause_phrases_with_sect"));
        if !sect_pool.is_empty()
            && keyed_index(&format!("prose:{event_id}:{comp_id}:c_anch"), 2) == Some(0)
        {
            return pick_clause(&sect_pool, event_id, comp_id, "cause_sect", ctx)
                .map(|c| c.text)
                .unwrap_or_default();
        }
    }
    if can_anchor_place && matches!(ckey, "relic_claim" | "border_claim" | "ruin_delve") {
        let place_pool = strings(records.get("cause_phrases_with_place"));
        if !place_pool.is_empty()
            && keyed_index(&format!("prose:{event_id}:{comp_id}:c_anch"), 2) == Some(0)
        {
            return pick_clause(&place_pool, event_id, comp_id, "cause_place", ctx)
                .map(|c| c.text)
                .unwrap_or_default();
        }
    }
    let pool = strings(plain_bank.get(ckey));
    pick_clause(&pool, event_id, comp_id, "cause", ctx)
        .map(|c| c.text)
        .unwrap_or_default()
}

fn infer_cause_key(
    comp_id: &str,
    ctx: &ProseFilterContext,
    slots: &OrdMap<String, String>,
) -> &'static str {
    let slot = |k: &str| slots.get(k).map(String::as_str).unwrap_or("");
    let fam = slot("family_id");
    if matches!(
        comp_id,
        "coloc_bond" | "bond_formed" | "marriage" | "dao_lu_bond"
    ) {
        let b_oc = [ctx.outcome.as_str(), slot("tie_kind"), ctx.kind.as_str()]
            .into_iter()
            .find(|s| !s.is_empty())
            .unwrap_or("");
        if matches!(b_oc, "reconcile" | "reconciliation") {
            return "";
        }
        return if fam == "forbidden_bond" {
            "forbidden_bond"
        } else {
            ""
        };
    }
    if matches!(
        comp_id,
        "milestone_intent" | "milestone_outcome" | "milestone_complete"
    ) && (PEACEFUL_MILESTONE_KINDS.contains(&ctx.outcome.as_str())
        || (ctx.outcome.is_empty() && PEACEFUL_MILESTONE_KINDS.contains(&ctx.kind.as_str())))
    {
        return "";
    }
    if matches!(comp_id, "breakthrough" | "memory_entry") {
        return "";
    }
    let is_betrayal = matches!(comp_id, "coloc_betrayal" | "betrayal")
        || fam == "mentor_betrayal"
        || slot("mem_kind") == "betrayal"
        || matches!(ctx.outcome.as_str(), "betrayal" | "betrayed_by_ally");

    // 1. Explicit recorded `cause_kind` fact.
    let explicit = slot("cause_kind").to_ascii_lowercase();
    if !explicit.is_empty() {
        if explicit.contains("blood")
            || explicit.contains("vendetta")
            || explicit.contains("feud")
            || explicit.contains("revenge")
            || explicit.contains("kin")
            || explicit.contains("slain_mentor")
            || explicit.contains("master_slain")
        {
            return "blood_feud";
        }
        if explicit.contains("relic") || explicit.contains("item") || explicit.contains("treasure")
        {
            return "relic_claim";
        }
        if explicit.contains("oath") || explicit.contains("betray") || explicit.contains("traitor")
        {
            return if is_betrayal {
                "betrayal_motive"
            } else {
                "broken_oath"
            };
        }
        if explicit.contains("border")
            || explicit.contains("land")
            || explicit.contains("territory")
        {
            return "border_claim";
        }
        if explicit.contains("elder") || explicit.contains("sect") || explicit.contains("standing")
        {
            return "sect_standing";
        }
        if explicit.contains("trade")
            || explicit.contains("auction")
            || explicit.contains("debt")
            || explicit.contains("tribute")
        {
            return "trade_dispute";
        }
        if explicit.contains("war") {
            return "war_enemy";
        }
        if explicit.contains("rival") {
            return "rivalry";
        }
        if explicit.contains("honor") {
            return "duel_honor";
        }
        if explicit.contains("ruin") || explicit.contains("delve") {
            return "ruin_delve";
        }
    }

    // 2. Recorded emergent arc family.
    match fam {
        "blood_vendetta" => return "blood_feud",
        "forbidden_bond" => {
            return if is_betrayal {
                "betrayal_motive"
            } else {
                "forbidden_bond"
            };
        }
        "relic_scramble" => return "relic_claim",
        "mentor_betrayal" => return "betrayal_motive",
        "prodigy_rivalry" => return "rivalry",
        "sect_schism" => return "sect_schism",
        "fallen_sect_revival" => return "sect_revival",
        "hermit_inheritance" => return "inheritance",
        _ => {}
    }

    // 3. Recorded co-location hook fact.
    match slot("hook_kind") {
        "blood_feud" => return "blood_feud",
        "war_enemy" => return "war_enemy",
        "rival" => return "rivalry",
        "sect_duty" => return "sect_standing",
        "relic_contest" => return "relic_claim",
        "trade" => return "trade_dispute",
        "courtship" if !is_betrayal => return "forbidden_bond",
        _ => {}
    }

    // 4. Recorded tie / memory facts (never hash-invented).
    match slot("tie_kind").to_ascii_lowercase().as_str() {
        "feud" | "blood_feud" => return "blood_feud",
        "rival" | "enmity" => return "rivalry",
        "war_enemy" => return "war_enemy",
        _ => {}
    }
    let mk = {
        let m = slot("mem_kind");
        if !m.is_empty() {
            m
        } else {
            slot("memory_kind")
        }
    }
    .to_ascii_lowercase();
    match mk.as_str() {
        "slain_kin" | "slain_mentor" | "kin_slain" | "master_slain" => return "blood_feud",
        "betrayal" => {
            return if is_betrayal {
                "betrayal_motive"
            } else {
                "broken_oath"
            };
        }
        "relic_claim" => return "relic_claim",
        "sect_fall" => return "war_enemy",
        _ => {}
    }

    // 5. Explicit milestone, war, and schism event kinds.
    if ctx.kind == "avenge_fallen_kin"
        || matches!(ctx.outcome.as_str(), "avenged_kin" | "avenge_failed")
    {
        return "blood_feud";
    }
    if matches!(
        ctx.kind.as_str(),
        "usurp_elder_seat" | "claim_sect_elder_seat"
    ) || matches!(
        ctx.outcome.as_str(),
        "usurped_elder" | "usurped" | "repelled" | "claimed_elder_seat" | "elder_claim_repelled"
    ) {
        return "sect_standing";
    }
    if matches!(comp_id, "war_declared" | "war_ended") {
        return match ctx.kind.as_str() {
            "compact_enforce" => "",
            "vendetta" => "blood_feud",
            "relic" => "relic_claim",
            "border" | "territory" => "border_claim",
            _ => "",
        };
    }
    if comp_id == "sect_schism" {
        let sck = normalize_schism_kind(&ctx.kind, slot("cause_kind"));
        if !slot("other_sect").is_empty()
            && matches!(sck, "doctrine" | "succession" | "elder_revolt")
        {
            return "";
        }
        return "sect_schism";
    }
    if comp_id == "sect_shattered" {
        return "sect_schism";
    }

    // Grounded fallback: when no true fact, memory, tie, item, or event kind justifies a motive,
    // return empty so neutral factual prose is assembled without hash-invented causes (`T-071`).
    ""
}
