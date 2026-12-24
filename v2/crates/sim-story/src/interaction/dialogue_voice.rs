//! Dialogue voice and attitude-band helpers backed by `sim_rules::interaction_rules`
//! and `npc_dialogue_lines.json` (`1.25 MB` bilingual prose tables).

use serde::{Deserialize, Serialize};
use sim_data::{NpcDialogueLinesDef, PersonRecord};
use sim_rules::interaction_rules::{
    HaggleOptions, HagglePrices, attitude_band, band_rank, can_trade_item, haggle_prices,
    trade_item_tier,
};
use sim_rules::text::{DialogueRenderReq, ProseComposer};
use sim_state::WorldDb;

/// Voice archetype resolved from an NPC's attitude band and realm gap.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct VoiceProfile {
    /// Attitude band label (`"hostile"`, `"cold"`, `"neutral"`, `"warm"`, `"friendly"`, `"close"`).
    pub band: String,
    /// Numeric attitude rank (`0..=5`).
    pub rank: usize,
    /// Honorific register (`"senior"`, `"peer"`, `"junior"`, `"hostile"`).
    pub register: String,
}

/// Structured localized dialogue line produced by an interaction verb.
#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DialogueLine {
    /// Source table / key identifier (`"person_lines"`, `"bond_lines"`, `"world_flag_lines"`, `"lines"`, `"composer"`).
    pub line_key: String,
    /// Voice band tag used to select the line.
    pub band: String,
    /// Speaker person ID.
    pub speaker_id: String,
    /// Rendered dialogue text in the active locale.
    #[serde(default)]
    pub text: String,
    /// Native Vietnamese text sourced from `npc_dialogue_lines.json`.
    #[serde(default)]
    pub text_vi: String,
    /// Native English prose (never copied from Vietnamese).
    #[serde(default)]
    pub text_en: String,
}

/// Maps integer attitude to its canonical band via `sim_rules::interaction_rules::attitude_band`.
#[must_use]
pub fn npc_attitude_band(attitude: i64) -> &'static str {
    attitude_band(attitude, None)
}

/// Resolves an NPC's [`VoiceProfile`] relative to the speaker's and listener's realm indices.
#[must_use]
pub fn resolve_voice_profile(
    attitude: i64,
    speaker_realm: i64,
    listener_realm: i64,
) -> VoiceProfile {
    let band = npc_attitude_band(attitude);
    let rank = band_rank(band);
    let register = if rank <= 1 {
        "hostile"
    } else if speaker_realm > listener_realm {
        "senior"
    } else if speaker_realm < listener_realm {
        "junior"
    } else {
        "peer"
    };
    VoiceProfile {
        band: band.to_owned(),
        rank,
        register: register.to_owned(),
    }
}

/// Inputs for rendering one authored bilingual line from `npc_dialogue_lines.json`.
#[derive(Debug, Clone)]
pub struct BilingualLineInput<'a> {
    pub db: &'a WorldDb,
    pub dl: &'a NpcDialogueLinesDef,
    pub speaker: &'a PersonRecord,
    pub listener_name: &'a str,
    pub listener_realm: i64,
    pub verb: &'a str,
    pub result: &'a str,
    pub attitude: i64,
    pub bond_ties: &'a [String],
    pub param_text: &'a str,
    pub seed_key: &'a str,
    pub locale: &'a str,
}

/// Selects and interpolates a genuine bilingual dialogue line from `npc_dialogue_lines.json`
/// (`person_lines`, `bond_lines`, `world_flag_lines`, `lines`, `regional_rumours`, `tone_by_trait`,
/// `address_table`).
#[must_use]
pub fn select_dialogue_line_bilingual(input: &BilingualLineInput<'_>) -> DialogueLine {
    let voice = resolve_voice_profile(
        input.attitude,
        input.speaker.realm_index,
        input.listener_realm,
    );
    let mut traits: Vec<String> = input
        .speaker
        .traits
        .iter()
        .filter_map(|v| v.as_str().map(str::to_owned))
        .collect();
    if let Some(nt) = input.speaker.npc_traits.as_ref() {
        traits.extend(nt.personality.iter().cloned());
    }
    let sect_key = input
        .speaker
        .parsed_sect_id()
        .and_then(|sid| input.db.sects.get(sid))
        .map_or("", |s| s.key.as_str());
    let (place_name, region_id) = input
        .speaker
        .location_id
        .as_deref()
        .and_then(|lid| sim_state::parse_prefixed_id("l", lid))
        .and_then(|pl| input.db.places.get(pl))
        .map_or(("", None), |pl| {
            let rid = pl
                .region_id
                .as_deref()
                .and_then(|r| r.strip_prefix('r'))
                .and_then(|d| d.parse::<u32>().ok());
            (pl.name.as_str(), rid)
        });
    let world_flags: Vec<String> = input
        .db
        .event_store
        .flags
        .values()
        .filter(|f| f.scope_id == "world")
        .map(|f| f.name.clone())
        .collect();
    let req = DialogueRenderReq {
        verb: input.verb,
        result: input.result,
        band: &voice.band,
        seniority: &voice.register,
        cast_key: input.speaker.cast_key.as_deref().unwrap_or(""),
        traits: &traits,
        npc_name: &input.speaker.name,
        speaker_sect: sect_key,
        region_id,
        world_flags: &world_flags,
        bond_ties: input.bond_ties,
        player_name: input.listener_name,
        place_name,
        realm_index: input.speaker.realm_index,
        gender: input.speaker.gender.as_deref().unwrap_or(""),
        param_text: input.param_text,
        seed_key: input.seed_key,
    };
    let rendered = ProseComposer::render_dialogue(input.dl, &req, input.locale);
    DialogueLine {
        line_key: rendered.source_tier,
        band: voice.band,
        speaker_id: input.speaker.id.clone(),
        text: rendered.text,
        text_vi: rendered.text_vi,
        text_en: rendered.text_en,
    }
}

/// Selects a deterministic greeting line for `speaker`, using the cached `npc_dialogue_lines.json`
/// bundle when loaded (never falling back to raw key strings).
#[must_use]
pub fn select_greeting_line(
    speaker_id: &str,
    speaker: &PersonRecord,
    listener_realm: i64,
    attitude: i64,
) -> DialogueLine {
    let voice = resolve_voice_profile(attitude, speaker.realm_index, listener_realm);
    let empty_dl = NpcDialogueLinesDef::default();
    let cached = crate::data_cache::get_cached_story_data();
    let dl = cached
        .as_deref()
        .map_or(&empty_dl, |c| &c.npc_dialogue_lines);
    let mut traits: Vec<String> = speaker
        .traits
        .iter()
        .filter_map(|v| v.as_str().map(str::to_owned))
        .collect();
    if let Some(nt) = speaker.npc_traits.as_ref() {
        traits.extend(nt.personality.iter().cloned());
    }
    let req = DialogueRenderReq {
        verb: "greet",
        result: "accept",
        band: &voice.band,
        seniority: &voice.register,
        cast_key: speaker.cast_key.as_deref().unwrap_or(""),
        traits: &traits,
        npc_name: &speaker.name,
        speaker_sect: speaker.sect_id.as_deref().unwrap_or(""),
        region_id: None,
        world_flags: &[],
        bond_ties: &[],
        player_name: "Fellow Cultivator",
        place_name: "",
        realm_index: speaker.realm_index,
        gender: speaker.gender.as_deref().unwrap_or(""),
        param_text: "",
        seed_key: speaker_id,
    };
    let rendered = ProseComposer::render_dialogue(dl, &req, "en");
    DialogueLine {
        line_key: rendered.source_tier,
        band: voice.band,
        speaker_id: speaker_id.to_owned(),
        text: rendered.text,
        text_vi: rendered.text_vi,
        text_en: rendered.text_en,
    }
}

/// Request payload for [`haggle_quote`].
#[derive(Debug, Clone, Copy)]
pub struct HaggleQuoteReq<'a> {
    /// Base buy price before haggling.
    pub base_buy: i64,
    /// Base sell price before haggling.
    pub base_sell: i64,
    /// Whether haggling modifiers apply.
    pub haggled: bool,
    /// When `true`, skips haggle multipliers (raw goods).
    pub exempt: bool,
    /// Item kind slug.
    pub item_kind: &'a str,
    /// Item rarity integer.
    pub item_rarity: i64,
    /// Regional median rarity.
    pub median_rarity: f64,
    /// NPC attitude score.
    pub attitude: i64,
}

/// Computes a pure no-arbitrage haggle quote via `sim_rules::interaction_rules::haggle_prices`.
#[must_use]
pub fn haggle_quote(req: &HaggleQuoteReq<'_>) -> Option<HagglePrices> {
    let band = npc_attitude_band(req.attitude);
    let tier = trade_item_tier(req.item_kind, req.item_rarity, req.median_rarity);
    let required_band = match tier {
        "treasure" => "friendly",
        "better" => "warm",
        _ => "neutral",
    };
    if !can_trade_item(band, required_band) {
        return None;
    }
    let opts = HaggleOptions {
        exempt: req.exempt,
        ..HaggleOptions::default()
    };
    Some(haggle_prices(
        req.base_buy,
        req.base_sell,
        req.haggled,
        opts,
    ))
}
