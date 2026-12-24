//! Dialogue voice and attitude-band helpers backed by `sim_rules::interaction_rules`.

use serde::{Deserialize, Serialize};
use sim_data::PersonRecord;
use sim_rules::interaction_rules::{
    HaggleOptions, HagglePrices, attitude_band, band_rank, can_trade_item, haggle_prices,
    trade_item_tier,
};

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

/// Structured localized dialogue line key produced by an interaction verb.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DialogueLine {
    /// Localization key in `npc_dialogue_lines.json`.
    pub line_key: String,
    /// Voice band tag used to select the line.
    pub band: String,
    /// Speaker person ID.
    pub speaker_id: String,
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

/// Selects a deterministic greeting dialogue key for `speaker`.
#[must_use]
pub fn select_greeting_line(
    speaker_id: &str,
    speaker: &PersonRecord,
    listener_realm: i64,
    attitude: i64,
) -> DialogueLine {
    let voice = resolve_voice_profile(attitude, speaker.realm_index, listener_realm);
    DialogueLine {
        line_key: format!("dialogue.greet.{}.{}", voice.band, voice.register),
        band: voice.band,
        speaker_id: speaker_id.to_owned(),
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
