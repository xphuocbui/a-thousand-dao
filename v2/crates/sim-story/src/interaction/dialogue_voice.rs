//! Dialogue voice and attitude-band helpers backed by `sim_rules::interaction_rules`,
//! `npc_dialogue_lines.json`, and loaded `DialogueOverlays` (`l10n/{en,zh_CN}/npc_dialogue_lines.json`).

use serde::{Deserialize, Serialize};
use sim_core::PersonId;
use sim_data::{DataVal, NpcDialogueLinesDef, PersonRecord};
use sim_rules::interaction_rules::{
    HaggleOptions, HagglePrices, attitude_band, can_trade_item, haggle_prices, trade_item_tier,
    try_band_rank,
};
use sim_rules::text::{
    DialogueExtras, DialogueOverlays, DialogueRenderReq, ListenerTie, render_dialogue_localized,
};
use sim_state::WorldDb;

/// Voice archetype resolved from an NPC's attitude band and realm gap.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct VoiceProfile {
    /// Attitude band label (`"hostile"`, `"cold"`, `"neutral"`, `"warm"`, `"friendly"`, `"close"`).
    pub band: String,
    /// Numeric attitude rank (`0..=5`).
    pub rank: usize,
    /// Honorific register (`"senior"`, `"peer"`, `"junior"`, `"cold"`, `"hostile"`).
    pub register: String,
    /// Orthogonal hierarchy seniority (`"senior"`, `"peer"`, `"junior"`) independent of attitude band (`RC15-4B-P1-08`).
    #[serde(default)]
    pub seniority: String,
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
    /// Native English prose (sourced from `en` overlay when installed, never copied from Vietnamese).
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
    let rank = try_band_rank(band).unwrap_or(2);
    let seniority = if speaker_realm > listener_realm {
        "senior"
    } else if speaker_realm < listener_realm {
        "junior"
    } else {
        "peer"
    };
    let register = if rank == 0 {
        "hostile"
    } else if rank == 1 {
        "cold"
    } else {
        seniority
    };
    VoiceProfile {
        band: band.to_owned(),
        rank,
        register: register.to_owned(),
        seniority: seniority.to_owned(),
    }
}

/// Resolves `su_do` seniority from `master_id` or canonical `tie.pin["su_do"]` (`RC16-4B-P1-07`).
#[must_use]
pub fn resolve_su_do_seniority<'a>(
    db: Option<&WorldDb>,
    speaker: &PersonRecord,
    listener: Option<&PersonRecord>,
    base_seniority: &'a str,
) -> &'a str {
    let Some(lp) = listener else {
        return base_seniority;
    };
    if lp.master_id.as_deref() == Some(speaker.id.as_str()) {
        return "senior";
    }
    if speaker.master_id.as_deref() == Some(lp.id.as_str()) {
        return "junior";
    }
    if let Some(w) = db
        && let (Ok(spid), Ok(lpid)) = (speaker.id.parse::<PersonId>(), lp.id.parse::<PersonId>())
        && let Some(tid) = w.tie_by_pair(spid, lpid)
        && let Some(tie) = w.ties.get(tid)
        && let Some(su_do_val) = tie.pin.as_ref().and_then(|p| p.get("su_do"))
        && let Some(master_s) = su_do_val.as_str().or_else(|| {
            su_do_val
                .as_object()
                .and_then(|sd| sd.get("master").or_else(|| sd.get("master_id")))
                .and_then(serde_json::Value::as_str)
        })
    {
        if master_s == speaker.id {
            return "senior";
        }
        if master_s == lp.id {
            return "junior";
        }
    }
    base_seniority
}

/// Inputs for rendering one authored bilingual line from `npc_dialogue_lines.json`.
#[derive(Debug, Clone)]
pub struct BilingualLineInput<'a> {
    pub db: &'a WorldDb,
    pub dl: &'a NpcDialogueLinesDef,
    pub speaker: &'a PersonRecord,
    pub listener_id: Option<PersonId>,
    pub listener_name: &'a str,
    pub listener_realm: i64,
    pub verb: &'a str,
    pub result: &'a str,
    pub attitude: i64,
    pub bond_ties: &'a [String],
    pub target_cast_key: &'a str,
    pub param_text: &'a str,
    pub seed_key: &'a str,
    pub locale: &'a str,
}

/// Selects and interpolates a genuine localized dialogue line using `DialogueOverlays`
/// (`en` and `zh_CN`) and populated [`DialogueExtras`].
#[must_use]
pub fn select_dialogue_line_bilingual(input: &BilingualLineInput<'_>) -> DialogueLine {
    select_dialogue_line_bilingual_with_lore(input, None)
}

/// Internal variant of [`select_dialogue_line_bilingual`] supplying dynamic `{history}` / `{rumour}` lore.
#[must_use]
pub(super) fn select_dialogue_line_bilingual_with_lore(
    input: &BilingualLineInput<'_>,
    lore: Option<&crate::interaction::verb_lore::LoreSnippet>,
) -> DialogueLine {
    let cached = crate::data_cache::get_cached_story_data();
    let fallback_ov = crate::data_cache::get_dialogue_overlays();
    let overlays = cached
        .as_deref()
        .map_or(fallback_ov.as_ref(), |c| &c.dialogue_overlays);
    let listener = input
        .listener_id
        .and_then(|pid| input.db.people.get(pid))
        .or_else(|| {
            input
                .db
                .ledger
                .player_id()
                .and_then(|pid| input.db.people.get(pid))
                .filter(|p| p.name == input.listener_name)
        })
        .or_else(|| {
            input
                .db
                .people
                .iter()
                .map(|(_, p)| p)
                .find(|p| p.name == input.listener_name)
        });
    let closed_story_ids: Vec<String> = input
        .db
        .event_store
        .stories
        .values()
        .filter(|s| s.status != "active")
        .map(|s| s.story_id.clone())
        .collect();
    let mut owned_ties: Vec<(String, Vec<String>, String)> = Vec::new();
    if let Some(lp) = listener
        && let Ok(lpid) = lp.id.parse::<PersonId>()
    {
        for &tid in input.db.ties_by_person(lpid) {
            let Some(rec) = input.db.ties.get(tid) else {
                continue;
            };
            let Some(other_pid) = sim_world::ties::ties_ops::other_endpoint(rec, lpid) else {
                continue;
            };
            let Some(op) = input.db.people.get(other_pid) else {
                continue;
            };
            let Some(ck) = op.cast_key.as_deref().filter(|s| !s.is_empty()) else {
                continue;
            };
            let mut kinds = Vec::new();
            if let Some(pin) = rec.pin.as_ref().and_then(serde_json::Value::as_object) {
                for (k, v) in pin {
                    if !matches!(v, serde_json::Value::Bool(false) | serde_json::Value::Null) {
                        kinds.push(k.clone());
                    }
                }
            }
            if let Some(sk) = rec
                .soft
                .as_ref()
                .and_then(|s| s.get("kind"))
                .and_then(serde_json::Value::as_str)
                && !sk.is_empty()
            {
                kinds.push(sk.to_owned());
            }
            if !kinds.is_empty() {
                owned_ties.push((ck.to_owned(), kinds, op.name.clone()));
            }
        }
    }
    let listener_ties: Vec<ListenerTie<'_>> = owned_ties
        .iter()
        .map(|(ck, kinds, name)| ListenerTie {
            cast_key: ck.as_str(),
            kinds: kinds.as_slice(),
            name: name.as_str(),
        })
        .collect();
    let listener_pid = listener.and_then(|lp| lp.id.parse::<PersonId>().ok());
    let (spouse_name, spouse_cast_key, late_spouse_name) =
        resolve_spouse_dialogue_ctx(input.db, input.speaker, listener_pid);
    let same_sect = listener.is_some_and(|lp| {
        lp.sect_id.as_deref().is_some_and(|s| !s.is_empty()) && lp.sect_id == input.speaker.sect_id
    });
    let speaker_sect_name = input
        .speaker
        .parsed_sect_id()
        .and_then(|sid| input.db.sects.get(sid))
        .map(|s| s.name.trim())
        .filter(|n| !n.is_empty())
        .unwrap_or("");
    // Cross-lane contract (`W11-03`): populate `spouse_cast_key` separately from gossip `target_cast_key`.
    let extras = DialogueExtras {
        target_cast_key: input.target_cast_key,
        spouse_cast_key,
        listener_ties: &listener_ties,
        listener_gender: listener.and_then(|lp| lp.gender.as_deref()).unwrap_or(""),
        same_sect,
        speaker_age: input.speaker.age,
        listener_age: listener.map_or(20.0, |lp| lp.age),
        speaker_looks_young: speaker_looks_young(input.speaker),
        closed_story_ids: &closed_story_ids,
        speaker_sect_name,
        spouse_name,
        late_spouse_name,
        item_name: input.param_text,
        lesson_text: input.param_text,
        history_text: lore.map_or("", |s| s.history_text.as_str()),
    };
    crate::interaction::verb_lore::render_dialogue_with_lore(input, overlays, &extras, lore)
}

/// Renders a dialogue line directly against explicit [`DialogueOverlays`] and [`DialogueExtras`].
#[must_use]
pub fn select_dialogue_line_localized(
    input: &BilingualLineInput<'_>,
    overlays: &DialogueOverlays,
    extras: &DialogueExtras<'_>,
) -> DialogueLine {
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
        .and_then(crate::data_cache::parse_place_id_any)
        .and_then(|pl| input.db.places.get(pl))
        .map_or(("", None), |pl| {
            let rid = pl
                .region_id
                .as_deref()
                .and_then(|r| r.strip_prefix('r'))
                .and_then(|d| d.parse::<u32>().ok());
            (pl.name.as_str(), rid)
        });
    let abs_season = crate::story_facts::abs_season_of_db(input.db);
    let world_flags: Vec<String> = input
        .db
        .event_store
        .flags
        .values()
        .filter(|f| {
            f.scope_id == "world"
                && crate::events::conditions::has_flag_active(
                    input.db, "world", &f.name, abs_season,
                )
        })
        .map(|f| f.name.clone())
        .collect();
    let listener_rec = input
        .listener_id
        .and_then(|pid| input.db.people.get(pid))
        .or_else(|| {
            input
                .db
                .people
                .iter()
                .map(|(_, p)| p)
                .find(|p| p.name == input.listener_name)
        });
    let eff_seniority = resolve_su_do_seniority(
        Some(input.db),
        input.speaker,
        listener_rec,
        &voice.seniority,
    );
    let req = DialogueRenderReq {
        verb: input.verb,
        result: input.result,
        band: &voice.band,
        seniority: eff_seniority,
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
    let rendered = render_dialogue_localized(input.dl, overlays, extras, &req, input.locale);
    DialogueLine {
        line_key: rendered.source_tier,
        band: voice.band,
        speaker_id: input.speaker.id.clone(),
        text: rendered.text,
        text_vi: rendered.text_vi,
        text_en: rendered.text_en,
    }
}

/// Selects a deterministic greeting line for `speaker`, routing through
/// [`render_dialogue_localized`] with cached `npc_dialogue_lines` and `DialogueOverlays`.
#[must_use]
pub fn select_greeting_line(
    speaker_id: &str,
    speaker: &PersonRecord,
    listener_realm: i64,
    attitude: i64,
) -> DialogueLine {
    select_greeting_line_inner(
        None,
        speaker_id,
        speaker,
        "Fellow Cultivator",
        listener_realm,
        attitude,
        "en",
    )
}

/// Extended greeting selector resolving `sect.key`, `spouse_cast_key`, `world_flags`, and active `locale`.
#[must_use]
pub fn select_greeting_line_ex(
    db: &WorldDb,
    speaker_id: &str,
    speaker: &PersonRecord,
    listener_name: &str,
    listener_realm: i64,
    attitude: i64,
    locale: &str,
) -> DialogueLine {
    select_greeting_line_inner(
        Some(db),
        speaker_id,
        speaker,
        listener_name,
        listener_realm,
        attitude,
        locale,
    )
}

fn select_greeting_line_inner(
    db: Option<&WorldDb>,
    speaker_id: &str,
    speaker: &PersonRecord,
    listener_name: &str,
    listener_realm: i64,
    attitude: i64,
    locale: &str,
) -> DialogueLine {
    let voice = resolve_voice_profile(attitude, speaker.realm_index, listener_realm);
    let empty_dl = NpcDialogueLinesDef::default();
    let cached = crate::data_cache::get_cached_story_data();
    let fallback_ov = crate::data_cache::get_dialogue_overlays();
    let dl = cached
        .as_deref()
        .map_or(&empty_dl, |c| &c.npc_dialogue_lines);
    let overlays = cached
        .as_deref()
        .map_or(fallback_ov.as_ref(), |c| &c.dialogue_overlays);
    let mut traits: Vec<String> = speaker
        .traits
        .iter()
        .filter_map(|v| v.as_str().map(str::to_owned))
        .collect();
    if let Some(nt) = speaker.npc_traits.as_ref() {
        traits.extend(nt.personality.iter().cloned());
    }
    let sect_key = db
        .and_then(|w| {
            speaker
                .parsed_sect_id()
                .and_then(|sid| w.sects.get(sid))
                .map(|s| s.key.trim())
                .filter(|k| !k.is_empty())
        })
        .unwrap_or("");
    let (place_name, region_id) = db
        .and_then(|w| {
            speaker
                .location_id
                .as_deref()
                .and_then(crate::data_cache::parse_place_id_any)
                .and_then(|pl| w.places.get(pl))
        })
        .map_or(("", None), |pl| {
            let rid = pl
                .region_id
                .as_deref()
                .and_then(|r| r.strip_prefix('r'))
                .and_then(|d| d.parse::<u32>().ok());
            (pl.name.as_str(), rid)
        });
    let world_flags: Vec<String> = db
        .map(|w| {
            let abs_season = crate::story_facts::abs_season_of_db(w);
            w.event_store
                .flags
                .values()
                .filter(|f| {
                    f.scope_id == "world"
                        && crate::events::conditions::has_flag_active(
                            w, "world", &f.name, abs_season,
                        )
                })
                .map(|f| f.name.clone())
                .collect()
        })
        .unwrap_or_default();
    let listener_pid = db.and_then(|w| {
        w.ledger
            .player_id()
            .filter(|&pid| w.people.get(pid).is_some_and(|p| p.name == listener_name))
    });
    let bond_ties: Vec<String> = db
        .zip(speaker_id.parse::<PersonId>().ok())
        .zip(listener_pid)
        .map(|((w, spid), lpid)| crate::interaction::verb_manuals::collect_pair_ties(w, lpid, spid))
        .unwrap_or_default();
    let (spouse_name, spouse_cast_key, late_spouse_name) = db
        .map(|w| resolve_spouse_dialogue_ctx(w, speaker, listener_pid))
        .unwrap_or(("", None, ""));
    let listener_rec = db
        .zip(listener_pid)
        .and_then(|(w, lpid)| w.people.get(lpid));
    let eff_seniority = resolve_su_do_seniority(db, speaker, listener_rec, &voice.seniority);
    let req = DialogueRenderReq {
        verb: "greet",
        result: "accept",
        band: &voice.band,
        seniority: eff_seniority,
        cast_key: speaker.cast_key.as_deref().unwrap_or(""),
        traits: &traits,
        npc_name: &speaker.name,
        speaker_sect: sect_key,
        region_id,
        world_flags: &world_flags,
        bond_ties: &bond_ties,
        player_name: listener_name,
        place_name,
        realm_index: speaker.realm_index,
        gender: speaker.gender.as_deref().unwrap_or(""),
        param_text: "",
        seed_key: speaker_id,
    };
    let speaker_sect_name = db
        .and_then(|w| {
            speaker
                .parsed_sect_id()
                .and_then(|sid| w.sects.get(sid))
                .map(|s| s.name.trim())
                .filter(|n| !n.is_empty())
        })
        .unwrap_or("");
    let extras = DialogueExtras {
        spouse_cast_key,
        speaker_sect_name,
        spouse_name,
        late_spouse_name,
        speaker_age: speaker.age,
        speaker_looks_young: speaker_looks_young(speaker),
        ..DialogueExtras::default()
    };
    let rendered = render_dialogue_localized(dl, overlays, &extras, &req, locale);
    DialogueLine {
        line_key: rendered.source_tier,
        band: voice.band,
        speaker_id: speaker_id.to_owned(),
        text: rendered.text,
        text_vi: rendered.text_vi,
        text_en: rendered.text_en,
    }
}

fn speaker_looks_young(speaker: &PersonRecord) -> bool {
    match speaker
        .visual_age_band
        .as_deref()
        .map(str::trim)
        .map(str::to_ascii_lowercase)
        .as_deref()
    {
        Some("young" | "youth" | "child" | "prime") => true,
        Some("elderly" | "old" | "aged" | "senior") => false,
        _ => speaker.age < 40.0 || speaker.realm_index >= 2,
    }
}

/// Ports `dialogue_voice.gd:921-982`: checks living `spouse_id` and living `dao_lu` ties,
/// suppresses 3rd-person spouse references when `spouse == listener_pid`, and resolves
/// `late_dao_lu` + string/object `late_spouse` (`RC504-P1-25`).
fn resolve_spouse_dialogue_ctx<'a>(
    db: &'a WorldDb,
    speaker: &'a PersonRecord,
    listener_pid: Option<PersonId>,
) -> (&'a str, Option<String>, &'a str) {
    let speaker_pid = speaker.id.parse::<PersonId>().ok();
    if let (Some(spid), Some(lpid)) = (speaker_pid, listener_pid)
        && (speaker.spouse_id.as_deref() == Some(lpid.to_string().as_str())
            || sim_world::ties::ties_ops::has_pin(db, spid, lpid, "dao_lu"))
    {
        return ("", None, "");
    }
    let mut living_spouse: Option<&PersonRecord> = speaker
        .spouse_id
        .as_deref()
        .and_then(|s| s.parse::<PersonId>().ok())
        .filter(|&pid| Some(pid) != listener_pid)
        .and_then(|pid| db.people.get(pid))
        .filter(|p| p.alive);
    if living_spouse.is_none()
        && let Some(spid) = speaker_pid
    {
        for &tid in db.ties_by_person(spid) {
            let Some(tie) = db.ties.get(tid) else {
                continue;
            };
            let is_dl = tie
                .pin
                .as_ref()
                .and_then(serde_json::Value::as_object)
                .is_some_and(|p| {
                    p.get("dao_lu").is_some_and(|v| {
                        !matches!(v, serde_json::Value::Bool(false) | serde_json::Value::Null)
                    })
                });
            if !is_dl {
                continue;
            }
            if let Some(oid) = sim_world::ties::ties_ops::other_endpoint(tie, spid)
                && Some(oid) != listener_pid
                && let Some(op) = db.people.get(oid)
                && op.alive
            {
                living_spouse = Some(op);
                break;
            }
        }
    }
    if let Some(sp) = living_spouse {
        return (
            sp.name.as_str(),
            sp.cast_key.clone().filter(|s| !s.is_empty()),
            "",
        );
    }
    let ms = speaker
        .marital_status
        .as_deref()
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase();
    if !matches!(ms.as_str(), "vowed_widow" | "widowed_open" | "widowed") {
        return ("", None, "");
    }
    let resolve_late_id_or_cast = |s: &'a str| -> Option<&'a str> {
        let trimmed = s.trim();
        if trimmed.is_empty() {
            return None;
        }
        if let Ok(pid) = trimmed.parse::<PersonId>() {
            return db
                .people
                .get(pid)
                .map(|p| p.name.trim())
                .filter(|n| !n.is_empty());
        }
        if trimmed.starts_with("p_") {
            return None;
        }
        db.people
            .iter()
            .map(|(_, p)| p)
            .find(|p| p.cast_key.as_deref() == Some(trimmed))
            .map(|p| p.name.trim())
            .filter(|n| !n.is_empty())
    };
    let clean_late_label = |s: &'a str| -> Option<&'a str> {
        if let Some(resolved) = resolve_late_id_or_cast(s) {
            return Some(resolved);
        }
        let mut t = s.trim();
        if t.is_empty() || is_raw_id_or_cast_key(t) {
            return None;
        }
        if let Some(idx) = t.find(" (") {
            t = t[..idx].trim();
        }
        let low = t.to_ascii_lowercase();
        if low.starts_with("late wife ") {
            t = t[10..].trim();
        } else if low.starts_with("late husband ") {
            t = t[13..].trim();
        } else if low.starts_with("late ") {
            return None;
        }
        (!t.is_empty() && !is_raw_id_or_cast_key(t)).then_some(t)
    };
    let late_name = speaker
        .late_dao_lu
        .as_ref()
        .and_then(|v| match v {
            serde_json::Value::String(s) => resolve_late_id_or_cast(s),
            serde_json::Value::Object(m) => m
                .get("name")
                .and_then(serde_json::Value::as_str)
                .and_then(clean_late_label),
            _ => None,
        })
        .or_else(|| {
            speaker.late_spouse.as_ref().and_then(|v| match v {
                serde_json::Value::String(s) => clean_late_label(s),
                serde_json::Value::Object(m) => m
                    .get("name")
                    .and_then(serde_json::Value::as_str)
                    .and_then(clean_late_label),
                _ => None,
            })
        })
        .unwrap_or("");
    ("", None, late_name)
}

fn is_raw_id_or_cast_key(s: &str) -> bool {
    if s.parse::<PersonId>().is_ok() || s.starts_with("p_") {
        return true;
    }
    s.contains('_')
        && !s.contains(char::is_whitespace)
        && s.bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'_' || b == b'-')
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
/// Uses `npc_interactions.json["knobs"]["trade_bands"]` defaults (`common=neutral`, `better=friendly`,
/// `treasure=close`).
#[must_use]
pub fn haggle_quote(req: &HaggleQuoteReq<'_>) -> Option<HagglePrices> {
    let band = npc_attitude_band(req.attitude);
    let tier = trade_item_tier(req.item_kind, req.item_rarity, req.median_rarity);
    let default_band = match tier {
        "treasure" => "close",
        "better" => "friendly",
        _ => "neutral",
    };
    let cached = crate::data_cache::get_cached_story_data();
    let required_band = cached
        .as_deref()
        .and_then(|c| c.npc_interactions.knobs.get("trade_bands"))
        .and_then(|m| m.get(tier))
        .and_then(DataVal::as_str)
        .unwrap_or(default_band);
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

/// Returns `true` when `npc` has an active Tier-1 direct-trade haggle discount (`haggle` or
/// `call_favour("trade_boon")`) stamped for `abs_season` (`RC16-4B-P2-19`, `IC-W16-M2-10`).
#[must_use]
pub fn is_npc_haggled_this_season(npc: &PersonRecord, abs_season: i64) -> bool {
    npc.interaction_flags
        .as_ref()
        .and_then(|f| f.get("haggled_season"))
        .and_then(serde_json::Value::as_i64)
        == Some(abs_season)
}
